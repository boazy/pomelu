import 'package:flutter_test/flutter_test.dart';
import 'package:hermes/core/theme/tokens.dart';
import 'package:hermes/features/chat/presentation/widgets/chat_chrome.dart';
import 'package:hermes/features/connection/presentation/connection_providers.dart';
import 'package:hermes/hermes/hermes_constants.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_host.dart';
import '../../support/fake_gateway.dart';
import '../../support/finders.dart';

/// A gateway whose waiting list is [waiting], or fails while [down].
class _WaitingApi extends FakeApi {
  Set<String> waiting = {};
  bool down = false;
  int reads = 0;

  @override
  Future<Set<String>> waitingSessions(String profile) async {
    reads++;
    if (down) throw StateError('offline');
    return {...waiting};
  }
}

Future<void> _show(
  WidgetTester tester,
  _WaitingApi api, {
  String current = 'bot-chat',
}) async {
  await tester.pumpWidget(
    appHost(
      ConversationsAction(profile: 'nova', current: current),
      overrides: [
        hermesApiProvider.overrideWithValue(api),
        serverRequestRouterProvider.overrideWithValue(null),
      ],
    ),
  );
  await tester.pump();
}

/// Unmounts it, so its read timer stops.
Future<void> _hide(WidgetTester tester) => tester.pumpWidget(const SizedBox());

Finder get _dot => find.byType(Badge);

void main() {
  testWidgets('an orange dot while another conversation waits, gone once '
      'nothing waits', (tester) async {
    final api = _WaitingApi()..waiting = {'local-c19'};
    await _show(tester, api);

    expect(_dot, findsOneWidget);
    final context = tester.element(_dot);
    expect(
      tester.widget<Badge>(_dot).backgroundColor,
      context.colors.attention,
    );
    expect(
      findByTooltip('Conversations: a question is waiting for you'),
      findsOneWidget,
    );

    // Answered elsewhere: the next read clears it.
    api.waiting = {};
    await tester.pump(HermesTimeouts.waitingPoll);
    await tester.pump();
    expect(_dot, findsNothing);
    expect(findByTooltip('Conversations'), findsOneWidget);

    // A new question in a conversation the app never opened shows up.
    api.waiting = {'local-d42'};
    await tester.pump(HermesTimeouts.waitingPoll);
    await tester.pump();
    expect(_dot, findsOneWidget);
    await _hide(tester);
  });

  testWidgets('no dot for the conversation on screen: its card is in view', (
    tester,
  ) async {
    final api = _WaitingApi()..waiting = {'local-c19'};
    await _show(tester, api, current: 'local-c19');
    expect(_dot, findsNothing);

    api.waiting = {'local-c19', 'bot-chat'};
    await tester.pump(HermesTimeouts.waitingPoll);
    await tester.pump();
    expect(_dot, findsOneWidget);
    await _hide(tester);
  });

  testWidgets('a failed read keeps the last answer', (tester) async {
    final api = _WaitingApi()..waiting = {'local-c19'};
    await _show(tester, api);
    expect(_dot, findsOneWidget);

    api.down = true;
    await tester.pump(HermesTimeouts.waitingPoll);
    await tester.pump();
    expect(api.reads, 2);
    expect(_dot, findsOneWidget);
    await _hide(tester);
  });
}
