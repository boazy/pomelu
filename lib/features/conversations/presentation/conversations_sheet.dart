import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/ui.dart';
import '../../../core/utils/failure_text.dart';
import '../../../core/utils/l10n_ext.dart';
import '../../sidebar/presentation/widgets/bot_row.dart' show relativeTime;
import 'conversations_providers.dart';

/// Bot [profile]'s conversations: its Bot Chat first, then the others,
/// whichever app or platform started them (Hermes Desktop, the Webapp,
/// Telegram, a cron job), newest first. A tap opens one.
Future<void> showConversations(BuildContext context, String profile) =>
    AppSheet.show<void>(
      context,
      title: context.l10n.conversationsAction,
      height: SheetHeight.capped,
      builder: (_) => ConversationsSheet(
        profile: profile,
        // The sheet's own context leaves with it: open from the page's.
        onOpen: (route) => context.go(route),
      ),
    );

class ConversationsSheet extends ConsumerWidget {
  const ConversationsSheet({
    required this.profile,
    required this.onOpen,
    super.key,
  });

  final String profile;

  /// Goes to a chat route once the sheet has closed.
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final spacing = context.spacing;
    final rows = ref.watch(botConversationsProvider(profile));
    void open(String route) {
      Navigator.of(context).pop();
      onOpen(route);
    }

    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.only(bottom: spacing.lg),
      children: [
        _Row(
          key: const Key('conversations-bot-chat'),
          icon: CupertinoIcons.chat_bubble_fill,
          title: l10n.conversationsBotChat,
          onTap: () => open(Routes.chatPath(profile)),
        ),
        ...switch (rows) {
          AsyncData(:final value) when value.isEmpty => [
            _Note(text: l10n.conversationsEmpty),
          ],
          AsyncData(:final value) => [
            for (final row in value)
              _Row(
                key: Key('conversation-${row.session.id}'),
                icon: CupertinoIcons.chat_bubble_2,
                title: row.session.title.isNotEmpty
                    ? row.session.title
                    : row.session.preview.isNotEmpty
                    ? row.session.preview
                    : l10n.conversationsUntitled,
                detail: [
                  if (row.session.source.isNotEmpty)
                    l10n.conversationsFrom(row.session.source),
                  relativeTime(
                    l10n,
                    row.session.lastActive ?? row.session.startedAt,
                    DateTime.now(),
                  ),
                ].where((s) => s.isNotEmpty).join(' · '),
                waiting: row.waiting,
                onTap: () => open(Routes.sessionPath(profile, row.session.id)),
              ),
          ],
          AsyncError(:final error) => [
            _Note(
              text: failureText(context, error),
              color: context.colors.danger,
              onRetry: () => ref.invalidate(botConversationsProvider(profile)),
            ),
          ],
          _ => [
            Padding(
              padding: EdgeInsets.all(spacing.lg),
              child: const Center(child: ShimmerLine()),
            ),
          ],
        },
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.onTap,
    super.key,
    this.detail = '',
    this.waiting = false,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool waiting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final colors = context.colors;
    final theme = Theme.of(context).textTheme;
    final inset = AppSheet.inset(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: spacing.minTouch),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: inset,
              vertical: spacing.sm,
            ),
            child: Row(
              children: [
                Icon(icon, size: spacing.lg, color: colors.textSecondary),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.bodyLarge,
                      ),
                      if (detail.isNotEmpty)
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      if (waiting)
                        Padding(
                          padding: EdgeInsets.only(top: spacing.xxs),
                          child: StatusDot(
                            kind: StatusKind.warn,
                            label: context.l10n.conversationsWaiting,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, this.color, this.onRetry});

  final String text;
  final Color? color;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final inset = AppSheet.inset(context);
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: inset,
        vertical: context.spacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: color),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(context.l10n.actionRetry),
            ),
        ],
      ),
    );
  }
}
