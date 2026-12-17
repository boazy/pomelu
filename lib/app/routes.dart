/// Route names and path builders. Keep all paths here.
abstract final class Routes {
  static const String home = '/';
  static const String settings = '/settings';
  static const String connectGuide = '/settings/connect';
  static const String share = '/share';

  static const String chatSegment = 'chat';

  static const String profileParam = 'profile';

  /// `/chat/:profile`, a sibling of [home].
  static const String chat = '/$chatSegment/:$profileParam';

  static String chatPath(String profile) =>
      '/$chatSegment/${Uri.encodeComponent(profile)}';

  static const String sessionSegment = 'session';
  static const String sessionParam = 'session';

  /// `session/:session` under [chat]: another conversation of the bot, over
  /// its Bot Chat, so back leads there.
  static const String session = '$sessionSegment/:$sessionParam';

  static String sessionPath(String profile, String sessionId) =>
      '${chatPath(profile)}/$sessionSegment/${Uri.encodeComponent(sessionId)}';

  /// `/screen/:profile`: a bot's screen, over its chat.
  static const String screen = '/screen/:$profileParam';

  static String screenPath(String profile) =>
      '/screen/${Uri.encodeComponent(profile)}';
}
