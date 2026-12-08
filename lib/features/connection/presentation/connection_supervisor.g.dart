// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'connection_supervisor.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Reconnects on network change and app resume, and when the gateway
/// refuses a stale token, looks for a new one where it can (an un-gated
/// gateway shows it on its index page). A refused password sign-in is not
/// retried: no password is stored, so the user signs in again in Settings.
///
/// A network change during a dial or a sign-in is left alone (it would
/// tear the fresh socket down); while connected only a dead socket is
/// redialled. Silent re-tries are capped at [AppConfig.reauthMaxAttempts]
/// in a row on a doubling [AppConfig.reauthBackoff], so a gateway that
/// hands out a token and then refuses it cannot loop. A re-try for a
/// client that is gone, or no longer `AuthRequired`, does nothing.

@ProviderFor(ConnectionSupervisor)
final connectionSupervisorProvider = ConnectionSupervisorProvider._();

/// Reconnects on network change and app resume, and when the gateway
/// refuses a stale token, looks for a new one where it can (an un-gated
/// gateway shows it on its index page). A refused password sign-in is not
/// retried: no password is stored, so the user signs in again in Settings.
///
/// A network change during a dial or a sign-in is left alone (it would
/// tear the fresh socket down); while connected only a dead socket is
/// redialled. Silent re-tries are capped at [AppConfig.reauthMaxAttempts]
/// in a row on a doubling [AppConfig.reauthBackoff], so a gateway that
/// hands out a token and then refuses it cannot loop. A re-try for a
/// client that is gone, or no longer `AuthRequired`, does nothing.
final class ConnectionSupervisorProvider
    extends $NotifierProvider<ConnectionSupervisor, void> {
  /// Reconnects on network change and app resume, and when the gateway
  /// refuses a stale token, looks for a new one where it can (an un-gated
  /// gateway shows it on its index page). A refused password sign-in is not
  /// retried: no password is stored, so the user signs in again in Settings.
  ///
  /// A network change during a dial or a sign-in is left alone (it would
  /// tear the fresh socket down); while connected only a dead socket is
  /// redialled. Silent re-tries are capped at [AppConfig.reauthMaxAttempts]
  /// in a row on a doubling [AppConfig.reauthBackoff], so a gateway that
  /// hands out a token and then refuses it cannot loop. A re-try for a
  /// client that is gone, or no longer `AuthRequired`, does nothing.
  ConnectionSupervisorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectionSupervisorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectionSupervisorHash();

  @$internal
  @override
  ConnectionSupervisor create() => ConnectionSupervisor();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$connectionSupervisorHash() =>
    r'b841605e7715b99cd7f44f398bd5d717f81bbf82';

/// Reconnects on network change and app resume, and when the gateway
/// refuses a stale token, looks for a new one where it can (an un-gated
/// gateway shows it on its index page). A refused password sign-in is not
/// retried: no password is stored, so the user signs in again in Settings.
///
/// A network change during a dial or a sign-in is left alone (it would
/// tear the fresh socket down); while connected only a dead socket is
/// redialled. Silent re-tries are capped at [AppConfig.reauthMaxAttempts]
/// in a row on a doubling [AppConfig.reauthBackoff], so a gateway that
/// hands out a token and then refuses it cannot loop. A re-try for a
/// client that is gone, or no longer `AuthRequired`, does nothing.

abstract class _$ConnectionSupervisor extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
