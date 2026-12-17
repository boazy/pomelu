import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/platform/app_visibility.dart';
import '../../../core/utils/app_logger.dart';
import '../../../hermes/api/hermes_api.dart';
import '../../../hermes/hermes_constants.dart';
import '../../../hermes/hermes_failure.dart';
import '../../../hermes/models/session_summary.dart';
import '../../connection/presentation/connection_providers.dart';

part 'conversations_providers.g.dart';

/// Bot [profile]'s conversations: the ids of its Bot Chat (its stored id
/// and the part it continues in), and the others from every app and
/// platform, newest first. Read each time the sheet opens.
typedef BotConversations = ({Set<String> botChat, List<SessionSummary> others});

@riverpod
Future<BotConversations> botConversations(Ref ref, String profile) async {
  final api = ref.watch(hermesApiProvider);
  if (api == null) throw NetworkFailure.notConnected;
  // The Bot Chat is hidden, so `GET /api/sessions` leaves it out; the title
  // lookup the chat opens it with finds it.
  final lookup = _botChat(api, profile);
  final rows = await api.botConversations(profile: profile);
  final botChat = await lookup;
  bool isBotChat(SessionSummary s) =>
      s.title.startsWith(HermesProtocol.botChatTitle);
  return (
    botChat: {
      if (botChat != null) ...{botChat.id, botChat.openId},
      for (final s in rows)
        if (isBotChat(s)) s.id,
    },
    others: [
      for (final s in rows)
        if (!isBotChat(s)) s,
    ],
  );
}

/// The Bot Chat, or null when the lookup failed: the list still shows,
/// only without the Bot Chat's waiting mark.
Future<SessionSummary?> _botChat(HermesApi api, String profile) async {
  try {
    return await api.findByTitle(profile, HermesProtocol.botChatTitle);
  } on HermesFailure catch (e) {
    log.w('bot chat lookup failed', error: e);
    return null;
  }
}

/// The conversations of bot [profile] whose agent waits on the user (an
/// approval or a question), by id; empty while not connected or unknown.
///
/// Read every [HermesTimeouts.waitingPoll] while the app is on screen, at
/// once when it comes back, and when a question opens or closes in a
/// session this app watches. Questions in the other sessions reach the app
/// only through this read.
@riverpod
class WaitingConversations extends _$WaitingConversations {
  @override
  Future<Set<String>> build(String profile) async {
    final api = ref.watch(hermesApiProvider);
    if (api == null) return const {};
    final router = ref.watch(serverRequestRouterProvider);
    final subs = [
      if (router != null) ...[
        router.arrivals.listen((_) => unawaited(refresh())),
        router.closed.listen((_) => unawaited(refresh())),
      ],
    ];
    final timer = Timer.periodic(HermesTimeouts.waitingPoll, (_) {
      if (appIsVisible) unawaited(refresh());
    });
    final lifecycle = AppLifecycleListener(onShow: () => unawaited(refresh()));
    ref.onDispose(() {
      timer.cancel();
      lifecycle.dispose();
      for (final s in subs) {
        unawaited(s.cancel());
      }
    });
    return await _read() ?? const {};
  }

  /// Reads the list again; a failed read keeps the last one.
  Future<void> refresh() async {
    final ids = await _read();
    if (ids != null && ref.mounted) state = AsyncData(ids);
  }

  Future<Set<String>?> _read() async {
    final api = ref.read(hermesApiProvider);
    if (api == null) return const {};
    try {
      return await api.waitingSessions(profile);
    } on Object catch (e) {
      log.w('waiting sessions unknown', error: e);
      return null;
    }
  }
}

/// The title of conversation [sessionId] of [profile] for its header; empty
/// when it has none or cannot be read.
@riverpod
Future<String> conversationTitle(
  Ref ref,
  String profile,
  String sessionId,
) async {
  final api = ref.watch(hermesApiProvider);
  if (api == null) return '';
  try {
    final row = await api.storedSession(storedId: sessionId, profile: profile);
    return row.title.isNotEmpty ? row.title : row.preview;
  } on HermesFailure catch (e) {
    log.w('conversation title unknown', error: e);
    return '';
  }
}
