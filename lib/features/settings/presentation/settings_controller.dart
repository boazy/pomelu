import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/utils/app_logger.dart';
import '../../../hermes/auth/auth_credential.dart';
import '../../../hermes/auth/browser_sign_in.dart';
import '../../../hermes/hermes_constants.dart';
import '../../../hermes/hermes_failure.dart';
import '../../../hermes/hermes_log.dart';
import '../../connection/domain/gateway_config.dart';
import '../../connection/presentation/connection_providers.dart';
import '../../notifications/presentation/push_registration.dart';
import '../domain/settings_form_state.dart';

part 'settings_controller.g.dart';

/// Installed app version, for the About row.
@riverpod
Future<String> appVersion(Ref ref) async =>
    (await PackageInfo.fromPlatform()).version;

/// Whether the form holds changes Save would write and closing would lose.
@riverpod
bool settingsDirty(Ref ref) => ref
    .watch(settingsControllerProvider)
    .isDirty(
      saved: ref.watch(gatewayConfigProvider),
      credential: ref.watch(credentialProvider),
    );

/// Drives the settings form: probe the URL, sign in, test, save.
///
/// Nothing is stored before [saveAndConnect], the password included. After
/// every `await` a result is dropped when the page is gone or the URL
/// changed meanwhile: it answers for another address (a token from host A
/// is never saved for host B). A started save runs to its end.
@riverpod
class SettingsController extends _$SettingsController {
  Timer? _debounce;

  /// Bumped when the URL changes and when the page closes.
  int _epoch = 0;

  /// The browser sign-in waiting for its code, if any.
  BrowserSignIn? _browser;

  @override
  SettingsFormState build() {
    ref.onDispose(() {
      _debounce?.cancel();
      _epoch++;
      _dropBrowserSignIn();
    });
    final config = ref.read(gatewayConfigProvider);
    final credential = ref.read(credentialProvider);
    unawaited(Future<void>.microtask(probe));
    return SettingsFormState(
      url: config?.url ?? AppConfig.defaultGatewayUrl,
      username: config?.username ?? '',
    ).withStored(config, credential);
  }

  Uri? get _uri => state.config.uri;

  bool _stale(int epoch) => !ref.mounted || epoch != _epoch;

  /// A credential belongs to one gateway: it goes when the URL points
  /// elsewhere and comes back when the saved URL is typed again.
  void setUrl(String value) {
    final saved = ref.read(gatewayConfigProvider);
    final same =
        saved != null &&
        GatewayConfig(url: value).normalizedUrl == saved.normalizedUrl;
    _epoch++;
    _dropBrowserSignIn();
    state = state
        .copyWith(
          url: value,
          probe: null,
          probing: false,
          signingIn: false,
          testing: false,
          testResult: null,
          error: null,
        )
        .withStored(saved, ref.read(credentialProvider), other: !same);
    _debounce?.cancel();
    _debounce = Timer(AppConfig.urlProbeDebounce, () => unawaited(probe()));
  }

  void setUsername(String value) =>
      state = state.copyWith(username: value, error: null);

  void setPassword(String value) =>
      state = state.copyWith(password: value, error: null);

  void setToken(String value) => state = state.copyWith(token: value);

  /// Runs [op] with [busy] set, dropping a stale result; [busy] is cleared
  /// whatever happens.
  Future<void> _run(
    String what,
    SettingsFormState Function(SettingsFormState s, bool on) busy,
    Future<SettingsFormState Function(SettingsFormState)> Function(int epoch)
    op,
  ) async {
    final epoch = _epoch;
    state = busy(state, true).copyWith(error: null);
    try {
      final apply = await op(epoch);
      if (!_stale(epoch)) state = apply(busy(state, false));
    } on Object catch (e, st) {
      log.w('$what failed', error: safeErrorText(e), stackTrace: st);
      if (!_stale(epoch)) state = busy(state, false).copyWith(error: e);
    }
  }

  /// Asks the gateway what it is and whether it is gated.
  Future<void> probe() async {
    if (!ref.mounted) return;
    final uri = _uri;
    if (uri == null) {
      state = state.copyWith(probe: null, probing: false);
      return;
    }
    await _run('probe', (s, on) => s.copyWith(probing: on), (_) async {
      final result = await ref.read(connectionServiceProvider).probe(uri);
      return (SettingsFormState s) => s.copyWith(probe: result);
    });
  }

  /// Password sign-in; the password stays in the form until a save.
  Future<void> signIn() async {
    final uri = _uri;
    if (uri == null || state.signingIn) return;
    state = state.copyWith(testResult: null);
    await _run('sign-in', (s, on) => s.copyWith(signingIn: on), (_) async {
      final credential = await ref
          .read(connectionServiceProvider)
          .signInBasic(
            base: uri,
            provider:
                state.probe?.passwordProvider?.name ??
                HermesProtocol.basicProvider,
            username: state.username.trim(),
            password: state.password,
          );
      return (SettingsFormState s) => s.copyWith(
        pendingCredential: credential,
        signedInAs: credential.username.isEmpty
            ? s.username.trim()
            : credential.username,
      );
    });
  }

  /// Sign-in on the gateway's own page in a browser tab (RFC 8252 with
  /// PKCE): the password is typed there, or filled by the browser's
  /// password manager, and never reaches the app.
  ///
  /// Only the current attempt touches the form: after [cancelBrowserSignIn],
  /// a new URL or a newer attempt, a late answer of this one (a token
  /// exchange already under way, say) is dropped, credential and busy flag
  /// alike.
  Future<void> signInWithBrowser() async {
    final uri = _uri;
    if (uri == null || state.signingIn) return;
    final epoch = _epoch;
    final browser = BrowserSignIn(
      open: _openSignInPage,
      returnTo: Uri(
        scheme: AppConfig.deepLinkScheme,
        host: AppConfig.deepLinkSignedInHost,
      ),
    );
    _browser = browser;
    bool current() => !_stale(epoch) && identical(_browser, browser);
    state = state.copyWith(signingIn: true, testResult: null, error: null);
    try {
      final credential = await ref
          .read(connectionServiceProvider)
          .signInWithBrowser(uri, browser, beforeRedeem: _untilInFront);
      if (!current()) return;
      state = state.copyWith(
        signingIn: false,
        pendingCredential: credential,
        username: credential.username,
        signedInAs: credential.username.isEmpty ? null : credential.username,
      );
    } on CancelledFailure {
      if (current()) state = state.copyWith(signingIn: false);
    } on Object catch (e, st) {
      log.w('browser sign-in failed', error: safeErrorText(e), stackTrace: st);
      if (current()) state = state.copyWith(signingIn: false, error: e);
    } finally {
      if (identical(_browser, browser)) _browser = null;
    }
  }

  /// Gives up on the browser sign-in: the form is free again at once, and
  /// whatever the attempt still brings back is dropped.
  void cancelBrowserSignIn() {
    if (_browser == null) return;
    _dropBrowserSignIn();
    state = state.copyWith(signingIn: false);
  }

  /// Retires the current browser attempt; it no longer touches the form.
  void _dropBrowserSignIn() {
    final browser = _browser;
    _browser = null;
    unawaited(browser?.cancel());
  }

  /// A browser tab over the app: closing it returns here.
  static Future<bool> _openSignInPage(Uri url) =>
      launchUrl(url, mode: LaunchMode.inAppBrowserView);

  /// Waits until the app is in front again (at most the code's lifetime).
  /// Android cuts an app behind the browser off the network, so the code
  /// redeemed at once fails (a DNS lookup refused); the page the browser
  /// lands on brings the app back, and the code is redeemed then.
  static Future<void> _untilInFront() async {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    final back = Completer<void>();
    final listener = AppLifecycleListener(
      onResume: () {
        if (!back.isCompleted) back.complete();
      },
    );
    try {
      await back.future.timeout(
        AppConfig.browserCodeLifetime,
        onTimeout: () {},
      );
    } finally {
      listener.dispose();
    }
  }

  /// Adopts the pasted token, for the gateway the URL names.
  void useToken() {
    final token = state.token.trim();
    final uri = _uri;
    if (token.isEmpty || uri == null) return;
    state = state.copyWith(
      pendingCredential: SessionTokenCredential(
        token,
        origin: gatewayOrigin(uri),
      ),
      testResult: null,
      error: null,
    );
  }

  /// HTTP and WebSocket round trip; an un-gated gateway's token is
  /// discovered first when none is held.
  Future<void> test() async {
    final uri = _uri;
    if (uri == null || state.testing) return;
    state = state.copyWith(testResult: null);
    await _run('connection test', (s, on) => s.copyWith(testing: on), (
      epoch,
    ) async {
      final service = ref.read(connectionServiceProvider);
      var credential = state.effectiveCredential;
      if (credential == null && !state.gated) {
        credential = await service.discoverToken(uri);
        if (!_stale(epoch) && credential != null) {
          state = state.copyWith(pendingCredential: credential);
        }
      }
      final result = await service.test(
        uri,
        credential ?? const NoCredential(),
      );
      return (SettingsFormState s) => s.copyWith(testResult: result);
    });
  }

  /// Stores the credential and the config, then nudges the supervisor.
  /// Returns whether the page may close. The password is never stored.
  ///
  /// The credential is written only when the form changed it, so a save
  /// while the gateway is down keeps the stored account. On a new address
  /// the old client stops first and the credential goes in before the
  /// config (which the client is built from), so no client dials with the
  /// other gateway's login. On the same address a new credential cycles
  /// the socket.
  Future<bool> saveAndConnect() async {
    final config = state.config;
    if (config.uri == null || state.saving) return false;
    state = state.copyWith(saving: true, error: null);
    final credential = state.effectiveCredential ?? const NoCredential();
    final changed = state.changesCredential(ref.read(credentialProvider));
    final same =
        ref.read(gatewayConfigProvider)?.normalizedUrl == config.normalizedUrl;
    // The password signed in already; only the tokens it got are kept.
    // Read now, so a page closed mid-save cannot cut it in half.
    final storage = ref.read(credentialStorageProvider);
    final credentials = ref.read(credentialProvider.notifier);
    final configs = ref.read(gatewayConfigProvider.notifier);
    final supervisor = ref.read(connectionSupervisorProvider.notifier);
    final oldClient = same ? null : ref.read(hermesClientProvider);
    final push = ref.read(pushRegistrationProvider.notifier);
    try {
      // While the old sign-in still works.
      if (!same || changed) await push.forget();
      await oldClient?.disconnect();
      if (changed) {
        await storage.forgetPassword();
        await credentials.set(credential);
      }
      await configs.save(config);
      await supervisor.reconnect(cycle: same && changed);
      if (ref.mounted) state = state.copyWith(saving: false);
      return true;
    } on Object catch (e, st) {
      log.w('save failed', error: safeErrorText(e), stackTrace: st);
      // The address did not change after all: the old client goes on.
      if (oldClient != null) {
        unawaited(_quietly('reconnect', oldClient.connect));
      }
      if (ref.mounted) state = state.copyWith(saving: false, error: e);
      return false;
    }
  }

  /// Drops the stored sign-in, keeps the URL, and cycles the socket that
  /// still runs on it. A sign-in only the form holds is only cleared from
  /// the form.
  Future<void> signOut() async {
    final saved = ref.read(gatewayConfigProvider);
    final unsaved =
        state.changesCredential(ref.read(credentialProvider)) ||
        saved?.normalizedUrl != state.config.normalizedUrl;
    if (unsaved) return _clearSignIn();
    final credentials = ref.read(credentialProvider.notifier);
    final storage = ref.read(credentialStorageProvider);
    final client = ref.read(hermesClientProvider);
    final push = ref.read(pushRegistrationProvider.notifier);
    try {
      await push.forget();
      await credentials.set(const NoCredential());
      await storage.forgetPassword();
    } on Object catch (e, st) {
      log.w('sign-out failed', error: safeErrorText(e), stackTrace: st);
      if (ref.mounted) state = state.copyWith(error: e);
      return;
    }
    if (ref.mounted) _clearSignIn();
    if (client == null) return;
    await _quietly('reconnect after sign-out', () async {
      await client.disconnect();
      await client.connect();
    });
  }

  void _clearSignIn() => state = state.withoutSignIn();

  static Future<void> _quietly(String what, Future<void> Function() op) async {
    try {
      await op();
    } on Object catch (e, st) {
      log.w('$what failed', error: safeErrorText(e), stackTrace: st);
    }
  }
}
