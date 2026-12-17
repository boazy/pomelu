part of '../chat_controller.dart';

/// Opens the chat once the gateway is up: for a bot, the session titled
/// [HermesProtocol.botChatTitle], made when the bot has none; for a
/// [SessionTarget], that stored session.
mixin _Opening on _$ChatController, _Session {
  @override
  Future<void> _open(_Run run) =>
      run.opening ??= _openOnce(run).whenComplete(() {
        run.opening = null;
        if (!run.openAgain) return;
        run.openAgain = false;
        if (!run.live || state.runtimeId.isNotEmpty) return;
        state = state.copyWith(error: null, loading: true);
        unawaited(_open(run));
      });

  Future<void> _openOnce(_Run run) async {
    try {
      if (!run.client.isConnected) {
        final up = await run.client.states
            .firstWhere(
              (s) => s is Connected,
              orElse: () => const Disconnected(),
            )
            .timeout(HermesTimeouts.wsConnect);
        if (up is! Connected) throw NetworkFailure.notConnected;
      }
      if (!run.live) return;
      final generation = run.generation;
      await _bind(run, await _openBotChat(run), expected: generation);
    } on HermesFailure catch (e) {
      _openFailed(run, e);
    } on TimeoutException {
      _openFailed(run, NetworkFailure.notConnected);
    } on Object catch (e, st) {
      // A bug must not leave the chat loading for ever.
      log.e('opening the chat failed', error: e, stackTrace: st);
      _openFailed(run, ProtocolFailure('opening the chat failed', cause: e));
    }
  }

  void _openFailed(_Run run, HermesFailure e) {
    if (run.live) state = state.copyWith(loading: false, error: e);
  }

  /// The bot's Bot Chat. Hermes 0.23's titled `session.create` opens the
  /// session holding the title, or makes it: two phones opening at once get
  /// the same chat.
  Future<SessionResume> _openBotChat(_Run run) async {
    final profile = target.profile;
    if (target case SessionTarget(:final sessionId)) {
      return run.api.resumeSession(storedId: sessionId, profile: profile);
    }
    final existing = await run.api.findByTitle(
      profile,
      HermesProtocol.botChatTitle,
    );
    if (existing != null) {
      return run.api.resumeSession(storedId: existing.openId, profile: profile);
    }
    return run.api.createSession(
      profile: profile,
      title: HermesProtocol.botChatTitle,
      hidden: true,
      followProfileConfig: true,
    );
  }
}
