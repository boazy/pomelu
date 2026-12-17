import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hermes/features/connection/presentation/connection_providers.dart';
import 'package:hermes/features/conversations/presentation/conversations_sheet.dart';
import 'package:hermes/hermes/hermes_failure.dart';
import 'package:hermes/hermes/models/session_summary.dart';

import '../../support/app_host.dart';
import '../../support/fake_gateway.dart';

/// A gateway like Hermes 0.23: its REST list leaves out the hidden Bot Chat
/// (`bot-chat`, continued in `bot-chat-2`), which only the title lookup
/// finds.
class _ListApi extends FakeApi {
  Set<String> waiting = {};
  bool lookupDown = false;

  @override
  Future<List<SessionSummary>> botConversations({
    required String profile,
    int limit = 0,
  }) async => const [
    SessionSummary(id: 'local-c19', title: 'Drive cleanup', source: 'desktop'),
  ];

  @override
  Future<SessionSummary?> findByTitle(String profile, String title) async {
    if (lookupDown) throw NetworkFailure.notConnected;
    return SessionSummary(
      id: 'bot-chat',
      resolvedId: 'bot-chat-2',
      title: title,
      hidden: true,
    );
  }

  @override
  Future<Set<String>> waitingSessions(String profile) async => {...waiting};
}

Future<void> _show(WidgetTester tester, _ListApi api) async {
  await tester.pumpWidget(
    appHost(
      ConversationsSheet(profile: 'nova', onOpen: (_) {}),
      overrides: [
        hermesApiProvider.overrideWithValue(api),
        serverRequestRouterProvider.overrideWithValue(null),
      ],
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Unmounts it, so the waiting read's timer stops.
Future<void> _hide(WidgetTester tester) => tester.pumpWidget(const SizedBox());

Finder _waitingIn(String rowKey) => find.descendant(
  of: find.byKey(Key(rowKey)),
  matching: find.text('Waiting for you'),
);

void main() {
  testWidgets('the Bot Chat row is marked while its agent waits, though the '
      'REST list leaves the hidden Bot Chat out', (tester) async {
    // Waiting in the part the Bot Chat continues in.
    final api = _ListApi()..waiting = {'bot-chat-2'};
    await _show(tester, api);

    expect(_waitingIn('conversations-bot-chat'), findsOneWidget);
    expect(_waitingIn('conversation-local-c19'), findsNothing);
    await _hide(tester);
  });

  testWidgets('another conversation waiting marks only its own row', (
    tester,
  ) async {
    final api = _ListApi()..waiting = {'local-c19'};
    await _show(tester, api);

    expect(_waitingIn('conversation-local-c19'), findsOneWidget);
    expect(_waitingIn('conversations-bot-chat'), findsNothing);
    await _hide(tester);
  });

  testWidgets('a failed Bot Chat lookup still lists the conversations', (
    tester,
  ) async {
    final api = _ListApi()
      ..lookupDown = true
      ..waiting = {'local-c19'};
    await _show(tester, api);

    expect(find.text('Drive cleanup'), findsOneWidget);
    expect(_waitingIn('conversation-local-c19'), findsOneWidget);
    await _hide(tester);
  });
}
