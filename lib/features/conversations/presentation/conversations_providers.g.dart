// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'conversations_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(botConversations)
final botConversationsProvider = BotConversationsFamily._();

final class BotConversationsProvider
    extends
        $FunctionalProvider<
          AsyncValue<BotConversations>,
          BotConversations,
          FutureOr<BotConversations>
        >
    with $FutureModifier<BotConversations>, $FutureProvider<BotConversations> {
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
  $FutureProviderElement<BotConversations> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<BotConversations> create(Ref ref) {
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

String _$botConversationsHash() => r'dc09a1451a450b04792b8288c03d2691ec86bed0';

final class BotConversationsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<BotConversations>, String> {
  BotConversationsFamily._()
    : super(
        retry: null,
        name: r'botConversationsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  BotConversationsProvider call(String profile) =>
      BotConversationsProvider._(argument: profile, from: this);

  @override
  String toString() => r'botConversationsProvider';
}

/// The conversations of bot [profile] whose agent waits on the user (an
/// approval or a question), by id; empty while not connected or unknown.
///
/// Read every [HermesTimeouts.waitingPoll] while the app is on screen, at
/// once when it comes back, and when a question opens or closes in a
/// session this app watches. Questions in the other sessions reach the app
/// only through this read.

@ProviderFor(WaitingConversations)
final waitingConversationsProvider = WaitingConversationsFamily._();

/// The conversations of bot [profile] whose agent waits on the user (an
/// approval or a question), by id; empty while not connected or unknown.
///
/// Read every [HermesTimeouts.waitingPoll] while the app is on screen, at
/// once when it comes back, and when a question opens or closes in a
/// session this app watches. Questions in the other sessions reach the app
/// only through this read.
final class WaitingConversationsProvider
    extends $AsyncNotifierProvider<WaitingConversations, Set<String>> {
  /// The conversations of bot [profile] whose agent waits on the user (an
  /// approval or a question), by id; empty while not connected or unknown.
  ///
  /// Read every [HermesTimeouts.waitingPoll] while the app is on screen, at
  /// once when it comes back, and when a question opens or closes in a
  /// session this app watches. Questions in the other sessions reach the app
  /// only through this read.
  WaitingConversationsProvider._({
    required WaitingConversationsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'waitingConversationsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$waitingConversationsHash();

  @override
  String toString() {
    return r'waitingConversationsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  WaitingConversations create() => WaitingConversations();

  @override
  bool operator ==(Object other) {
    return other is WaitingConversationsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$waitingConversationsHash() =>
    r'62a2395219a95c31ecea135b5a8419e5521f1088';

/// The conversations of bot [profile] whose agent waits on the user (an
/// approval or a question), by id; empty while not connected or unknown.
///
/// Read every [HermesTimeouts.waitingPoll] while the app is on screen, at
/// once when it comes back, and when a question opens or closes in a
/// session this app watches. Questions in the other sessions reach the app
/// only through this read.

final class WaitingConversationsFamily extends $Family
    with
        $ClassFamilyOverride<
          WaitingConversations,
          AsyncValue<Set<String>>,
          Set<String>,
          FutureOr<Set<String>>,
          String
        > {
  WaitingConversationsFamily._()
    : super(
        retry: null,
        name: r'waitingConversationsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The conversations of bot [profile] whose agent waits on the user (an
  /// approval or a question), by id; empty while not connected or unknown.
  ///
  /// Read every [HermesTimeouts.waitingPoll] while the app is on screen, at
  /// once when it comes back, and when a question opens or closes in a
  /// session this app watches. Questions in the other sessions reach the app
  /// only through this read.

  WaitingConversationsProvider call(String profile) =>
      WaitingConversationsProvider._(argument: profile, from: this);

  @override
  String toString() => r'waitingConversationsProvider';
}

/// The conversations of bot [profile] whose agent waits on the user (an
/// approval or a question), by id; empty while not connected or unknown.
///
/// Read every [HermesTimeouts.waitingPoll] while the app is on screen, at
/// once when it comes back, and when a question opens or closes in a
/// session this app watches. Questions in the other sessions reach the app
/// only through this read.

abstract class _$WaitingConversations extends $AsyncNotifier<Set<String>> {
  late final _$args = ref.$arg as String;
  String get profile => _$args;

  FutureOr<Set<String>> build(String profile);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<Set<String>>, Set<String>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<Set<String>>, Set<String>>,
              AsyncValue<Set<String>>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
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
