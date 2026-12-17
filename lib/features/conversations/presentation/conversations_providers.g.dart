// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'conversations_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Bot [profile]'s conversations besides its Bot Chat, from every app and
/// platform, newest first; [ConversationRow.waiting] when the agent waits on
/// the user there. Read each time the sheet opens.

@ProviderFor(botConversations)
final botConversationsProvider = BotConversationsFamily._();

/// Bot [profile]'s conversations besides its Bot Chat, from every app and
/// platform, newest first; [ConversationRow.waiting] when the agent waits on
/// the user there. Read each time the sheet opens.

final class BotConversationsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ConversationRow>>,
          List<ConversationRow>,
          FutureOr<List<ConversationRow>>
        >
    with
        $FutureModifier<List<ConversationRow>>,
        $FutureProvider<List<ConversationRow>> {
  /// Bot [profile]'s conversations besides its Bot Chat, from every app and
  /// platform, newest first; [ConversationRow.waiting] when the agent waits on
  /// the user there. Read each time the sheet opens.
  BotConversationsProvider._({
    required BotConversationsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'botConversationsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$botConversationsHash();

  @override
  String toString() {
    return r'botConversationsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<ConversationRow>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ConversationRow>> create(Ref ref) {
    final argument = this.argument as String;
    return botConversations(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is BotConversationsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$botConversationsHash() => r'943c1e5e0ef8db9cbe46a4c85d4a539d70400336';

/// Bot [profile]'s conversations besides its Bot Chat, from every app and
/// platform, newest first; [ConversationRow.waiting] when the agent waits on
/// the user there. Read each time the sheet opens.

final class BotConversationsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<ConversationRow>>, String> {
  BotConversationsFamily._()
    : super(
        retry: null,
        name: r'botConversationsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Bot [profile]'s conversations besides its Bot Chat, from every app and
  /// platform, newest first; [ConversationRow.waiting] when the agent waits on
  /// the user there. Read each time the sheet opens.

  BotConversationsProvider call(String profile) =>
      BotConversationsProvider._(argument: profile, from: this);

  @override
  String toString() => r'botConversationsProvider';
}

/// The title of conversation [sessionId] of [profile] for its header; empty
/// when it has none or cannot be read.

@ProviderFor(conversationTitle)
final conversationTitleProvider = ConversationTitleFamily._();

/// The title of conversation [sessionId] of [profile] for its header; empty
/// when it has none or cannot be read.

final class ConversationTitleProvider
    extends $FunctionalProvider<AsyncValue<String>, String, FutureOr<String>>
    with $FutureModifier<String>, $FutureProvider<String> {
  /// The title of conversation [sessionId] of [profile] for its header; empty
  /// when it has none or cannot be read.
  ConversationTitleProvider._({
    required ConversationTitleFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: null,
         name: r'conversationTitleProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$conversationTitleHash();

  @override
  String toString() {
    return r'conversationTitleProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<String> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<String> create(Ref ref) {
    final argument = this.argument as (String, String);
    return conversationTitle(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is ConversationTitleProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$conversationTitleHash() => r'8f931a887362c1d3ee2365254c8c3a9f0422130a';

/// The title of conversation [sessionId] of [profile] for its header; empty
/// when it has none or cannot be read.

final class ConversationTitleFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<String>, (String, String)> {
  ConversationTitleFamily._()
    : super(
        retry: null,
        name: r'conversationTitleProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The title of conversation [sessionId] of [profile] for its header; empty
  /// when it has none or cannot be read.

  ConversationTitleProvider call(String profile, String sessionId) =>
      ConversationTitleProvider._(argument: (profile, sessionId), from: this);

  @override
  String toString() => r'conversationTitleProvider';
}
