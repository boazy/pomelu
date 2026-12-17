import 'package:freezed_annotation/freezed_annotation.dart';

part 'chat_target.freezed.dart';

/// What the user opened: a bot's one chat, its canonical "Bot Chat", or one
/// other conversation of the bot (a [SessionTarget]: started in another app,
/// on Telegram, by a cron job). Like a Telegram bot chat, a new conversation
/// starts inside the Bot Chat (see `SlashActions.startsOver`); the others
/// are opened from the bot's list of conversations or a notification.
@Freezed(copyWith: false)
sealed class ChatTarget with _$ChatTarget {
  const ChatTarget._();

  const factory ChatTarget.bot(String profile) = BotTarget;

  /// The stored session [sessionId] of bot [profile].
  const factory ChatTarget.session(String profile, String sessionId) =
      SessionTarget;

  static const String _botPrefix = 'bot:';
  static const String _sessionPrefix = 'session:';

  /// Stable key for providers and composer drafts.
  String get key => switch (this) {
    BotTarget(:final profile) => '$_botPrefix$profile',
    SessionTarget(:final profile, :final sessionId) =>
      '$_sessionPrefix${Uri.encodeComponent(profile)}|$sessionId',
  };

  /// Whether this is the bot's Bot Chat.
  bool get isBotChat => this is BotTarget;

  /// The target whose [key] is [key], or null when it names none.
  static ChatTarget? fromKey(String key) {
    if (key.startsWith(_botPrefix) && key.length > _botPrefix.length) {
      return ChatTarget.bot(key.substring(_botPrefix.length));
    }
    if (!key.startsWith(_sessionPrefix)) return null;
    final rest = key.substring(_sessionPrefix.length);
    final bar = rest.indexOf('|');
    if (bar <= 0 || bar == rest.length - 1) return null;
    return ChatTarget.session(
      Uri.decodeComponent(rest.substring(0, bar)),
      rest.substring(bar + 1),
    );
  }
}
