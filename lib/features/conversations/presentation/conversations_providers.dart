import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/utils/app_logger.dart';
import '../../../hermes/hermes_constants.dart';
import '../../../hermes/hermes_failure.dart';
import '../../../hermes/models/session_summary.dart';
import '../../connection/presentation/connection_providers.dart';

part 'conversations_providers.g.dart';

/// One row of a bot's Conversations sheet.
typedef ConversationRow = ({SessionSummary session, bool waiting});

/// Bot [profile]'s conversations besides its Bot Chat, from every app and
/// platform, newest first; [ConversationRow.waiting] when the agent waits on
/// the user there. Read each time the sheet opens.
@riverpod
Future<List<ConversationRow>> botConversations(Ref ref, String profile) async {
  final api = ref.watch(hermesApiProvider);
  if (api == null) throw NetworkFailure.notConnected;
  final marks = api.waitingSessions(profile).catchError((Object e) {
    // The list still helps without the marks.
    log.w('waiting sessions unknown', error: e);
    return <String>{};
  });
  final rows = await api.botConversations(profile: profile);
  final waiting = await marks;
  return [
    for (final s in rows)
      if (!s.title.startsWith(HermesProtocol.botChatTitle))
        (session: s, waiting: waiting.contains(s.id)),
  ];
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
