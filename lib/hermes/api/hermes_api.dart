import 'dart:convert';
import 'dart:io' show HttpHeaders;
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../client/hermes_client.dart';
import '../hermes_constants.dart';
import '../hermes_failure.dart';
import '../models/attach_result.dart';
import '../models/bot_cron_job.dart';
import '../models/bot_screen.dart';
import '../models/bot_skill.dart';
import '../models/bot_soul.dart';
import '../models/bot_toolset.dart';
import '../models/compress_result.dart';
import '../models/context_breakdown.dart';
import '../models/gateway_action.dart';
import '../models/json_converters.dart';
import '../models/json_parse.dart';
import '../models/model_options.dart';
import '../models/profile.dart';
import '../models/push_device.dart';
import '../models/session_message.dart';
import '../models/session_resume.dart';
import '../models/session_summary.dart';
import '../rpc/json_offload.dart';

part 'dashboard_routes.dart';
part 'media_routes.dart';
part 'model_routes.dart';
part 'profile_routes.dart';
part 'push_routes.dart';
part 'screen_routes.dart';

/// Typed façade over the gateway RPCs and REST routes the app needs. A
/// malformed row of a list is left out (and logged); the rest still load.
class HermesApi
    with
        _DashboardRoutes,
        _MediaRoutes,
        _ModelRoutes,
        _ProfileRoutes,
        _PushRoutes,
        _ScreenRoutes {
  /// The API of [_client]'s gateway.
  const HermesApi(this._client);

  @override
  final HermesClient _client;

  @override
  List<T> _rows<T>(
    Object? raw,
    T Function(Map<String, dynamic>) fromJson,
    String what, [
    bool Function(T)? keep,
  ]) => parseRows(raw, fromJson, what: what, log: _client.log, keep: keep);

  // ------------------------------------------------------------- roster

  /// Every bot (profile) with its sessions; one without a name is left out.
  Future<List<HermesProfile>> listProfiles() async {
    final res = await _client.call(HermesMethods.profilesList, const {
      'include_sessions': true,
    }, HermesTimeouts.rpcStartup);
    return _rows(
      res['profiles'],
      HermesProfile.fromJson,
      'profile',
      (p) => p.name.isNotEmpty,
    );
  }

  /// A bot's avatar as a data URL, or null.
  Future<String?> profileAvatar(String name) async {
    final res = await _client.call(HermesMethods.profilesGetAsset, {
      'name': name,
      'asset': HermesProtocol.avatarAsset,
    });
    final d = res['data'];
    return res['found'] == true && d is String && d.isNotEmpty ? d : null;
  }

  // ----------------------------------------------------------- sessions

  /// The session of [profile] titled exactly [title] (the "Bot Chat").
  Future<SessionSummary?> findByTitle(String profile, String title) async {
    final res = await _client.call(HermesMethods.sessionList, {
      'profile': profile,
      'title': title,
      'limit': HermesLimits.titleLookupRows,
      'include_hidden': true,
    });
    final rows = _rows(
      res['sessions'],
      (row) => SessionSummary.fromJson({...row, 'profile': profile}),
      'session',
      (s) => s.id.isNotEmpty,
    );
    return rows.firstOrNull;
  }

  /// Starts a session of [profile]. [followProfileConfig] uses the bot's
  /// model. Hermes 0.23 refuses `cols` and `parent_session_id` here
  /// (`invalid_params`); `session.resume` still takes `cols`.
  Future<SessionResume> createSession({
    required String profile,
    String? title,
    bool hidden = false,
    bool followProfileConfig = false,
  }) async => _opened(
    profile,
    await _client.call(HermesMethods.sessionCreate, {
      'profile': profile,
      'source': HermesProtocol.sourceName,
      'title': ?title,
      if (hidden) 'hidden': true,
      if (followProfileConfig) 'follow_profile_config': true,
    }, HermesTimeouts.rpcStartup),
  );

  /// Brings the stored session back; with [deferHistory] the transcript is
  /// left to [history].
  Future<SessionResume> resumeSession({
    required String storedId,
    required String profile,
    bool deferHistory = true,
  }) async => _opened(
    profile,
    await _client.call(HermesMethods.sessionResume, {
      'session_id': storedId,
      'profile': profile,
      'cols': HermesLimits.terminalCols,
      'source': HermesProtocol.sourceName,
      'defer_history': deferHistory,
      'omit_messages': deferHistory,
    }, HermesTimeouts.rpcStartup),
  );

  /// Ends this app's hold on a live session; the stored chat stays and
  /// resumes later. Hermes 0.23 drops this socket's subscription
  /// (`session.detach`); with none held there is nothing to let go of.
  Future<void> closeSession(String runtimeId) async {
    final subscription = _client.subscription(runtimeId);
    if (subscription == null) return;
    await _client.call(HermesMethods.sessionDetach, {
      ..._client.sessionScope(runtimeId),
      'subscription_id': subscription,
    });
    _client.dropSubscription(runtimeId);
  }

  /// Whether the live session still has work that reports back into it: a
  /// running background process that tells it when it ends or prints a
  /// watched line, or a delegated task still at work. A check this gateway
  /// does not know counts as none; any other refusal throws, since a close
  /// on a guess would kill the work.
  Future<bool> awaitsBackgroundWork(String runtimeId) async {
    final [processes, children] = await Future.wait([
      _sessionWork(HermesMethods.processList, runtimeId),
      _sessionWork(HermesMethods.subagentList, runtimeId),
    ]);
    final running = processes['processes'];
    final busy = children['subagents'];
    return (running is List && running.any(_reportsBack)) ||
        (busy is List && busy.isNotEmpty);
  }

  Future<Map<String, dynamic>> _sessionWork(
    String method,
    String runtimeId,
  ) async {
    try {
      return await _client.call(
        method,
        _client.sessionScope(runtimeId),
        HermesTimeouts.rpcLiveness,
      );
    } on ServerFailure catch (e) {
      // `subagent.list` also refuses a live session whose socket it does not
      // see yet (4001), so only an unknown method is safe to read as none.
      if (e.rpcCode != HermesProtocol.errMethodNotFound) rethrow;
      _client.log('$method unknown to this gateway', e);
      return const {};
    }
  }

  static bool _reportsBack(Object? process) => switch (process) {
    {'status': 'running', 'notify_on_complete': true} => true,
    {'status': 'running', 'watch_patterns': [_, ...]} => true,
    _ => false,
  };

  /// Takes back the turn the user row [rowId] opened and every row after
  /// it, from an idle session; returns how many rows went.
  Future<int> rewindFrom(String runtimeId, int rowId) async {
    final res = await _mutate(runtimeId, HermesProtocol.mutateRewind, {
      'target_message_id': rowId,
    }, fencesRun: true);
    return const LooseInt().fromJson(res['rewound_count']);
  }

  /// The transcript of a live session.
  Future<List<SessionMessage>> history(String runtimeId) async {
    final res = await _client.call(
      HermesMethods.sessionHistory,
      _client.sessionScope(runtimeId),
      HermesTimeouts.rpcStartup,
    );
    return _rows(res['messages'], SessionMessage.fromJson, 'message');
  }

  /// Archives (or restores) a session and its compression lineage; the
  /// messages are kept. An archived Bot Chat gives up its title, so the
  /// next titled `session.create` makes a new one.
  Future<void> archiveSession({
    required String sessionId,
    required String profile,
    bool archived = true,
  }) => _mutate(sessionId, HermesProtocol.mutateArchive, {
    'archived': archived,
  }, profile: profile);

  /// The stored row of [storedId], live or not.
  Future<SessionSummary> storedSession({
    required String storedId,
    required String profile,
  }) async => parseObject(
    {
      ...await _client.http.json(
        'GET',
        HermesPaths.session(storedId),
        query: {'profile': profile},
      ),
      'profile': profile,
    },
    SessionSummary.fromJson,
    what: 'stored session',
  );

  /// One page of [profile]'s visible conversations this app started, newest
  /// first; a compacted one shows as its newest part.
  Future<List<SessionSummary>> appSessions({
    required String profile,
    int offset = 0,
  }) async {
    final json = await _client.http.json(
      'GET',
      HermesPaths.sessions,
      query: {
        'profile': profile,
        'sources':
            '${HermesProtocol.sourceName},${HermesProtocol.legacySource}',
        'archived': 'include',
        'limit': '${HermesLimits.sessionListPage}',
        'offset': '$offset',
      },
    );
    return _rows(
      json['sessions'],
      (row) => SessionSummary.fromJson({...row, 'profile': profile}),
      'session',
      (s) => s.id.isNotEmpty,
    );
  }

  /// [profile]'s visible conversations from every client and platform (its
  /// hidden Bot Chat aside), the most recently active first; a compacted
  /// one shows as its newest part.
  Future<List<SessionSummary>> botConversations({
    required String profile,
    int limit = HermesLimits.conversationListRows,
  }) async {
    final json = await _client.http.json(
      'GET',
      HermesPaths.sessions,
      query: {'profile': profile, 'order': 'recent', 'limit': '$limit'},
    );
    return _rows(
      json['sessions'],
      (row) => SessionSummary.fromJson({...row, 'profile': profile}),
      'session',
      (s) => s.id.isNotEmpty,
    );
  }

  /// The live sessions of [profile] whose turn waits on the user (an
  /// approval or a question): `session.active_list` rows with status
  /// `waiting`.
  Future<Set<String>> waitingSessions(String profile) async {
    final res = await _client.call(HermesMethods.sessionActiveList, {
      'profile': profile,
    }, HermesTimeouts.rpcLiveness);
    final rows = res['sessions'];
    return {
      if (rows is List)
        for (final row in rows)
          if (row is Map && row['status'] == 'waiting' && row['id'] is String)
            row['id'] as String,
    };
  }

  /// The saved transcript of [storedId]: its newest [limit] rows,
  /// compression ancestors included, images as `[image]`.
  Future<List<SessionMessage>> storedMessages({
    required String storedId,
    required String profile,
    int limit = HermesLimits.storedMessagesPage,
  }) async {
    final json = await _client.http.json(
      'GET',
      HermesPaths.sessionMessages(storedId),
      query: {
        'profile': profile,
        'limit': '$limit',
        'order': 'latest',
        'inline_images': 'false',
      },
    );
    return _rows(json['messages'], SessionMessage.fromJson, 'message');
  }

  /// Compacts a live session's context into a summary.
  Future<CompressResult> compress(String runtimeId) async => parseObject(
    await _mutate(
      runtimeId,
      HermesProtocol.mutateCompress,
      const {},
      fencesRun: true,
      timeout: HermesTimeouts.compress,
    ),
    CompressResult.fromJson,
    what: 'compress result',
  );

  /// One `session.mutate` of [sessionId]. The edit names the revision it
  /// expects (and, when [fencesRun], the run); this app keeps neither, so
  /// it asks with none and, as Hermes 0.23 intends, retries once with the
  /// fences its `revision_conflict` / `stale_generation` refusal carries.
  /// [profile] routes it, else the bot the session was opened for.
  Future<Map<String, dynamic>> _mutate(
    String sessionId,
    String operation,
    Map<String, dynamic> payload, {
    String? profile,
    bool fencesRun = false,
    Duration? timeout,
  }) async {
    Future<Map<String, dynamic>> send(int revision, int? generation) =>
        _client.call(HermesMethods.sessionMutate, {
          ..._client.sessionScope(sessionId),
          'profile': ?profile,
          'request_id': const Uuid().v4(),
          'expected_revision': revision,
          'operation': operation,
          'payload': payload,
          'expected_generation': ?generation,
        }, timeout);
    final generation = fencesRun
        ? _client.executionGeneration(sessionId) ?? 0
        : null;
    try {
      return await send(0, generation);
    } on ServerFailure catch (e) {
      final data = e.data;
      if (data is! Map ||
          !HermesProtocol.staleFenceReasons.contains(data['reason'])) {
        rethrow;
      }
      final revision = const LooseIntOrNull().fromJson(data['revision']);
      if (revision == null) rethrow;
      return send(
        revision,
        fencesRun
            ? const LooseIntOrNull().fromJson(data['execution_generation']) ??
                  generation
            : null,
      );
    }
  }

  /// What fills a live session's context window, with token estimates.
  Future<ContextBreakdown> contextBreakdown(String runtimeId) async =>
      parseObject(
        await _client.call(
          HermesMethods.sessionContextBreakdown,
          _client.sessionScope(runtimeId),
          HermesTimeouts.rpcStartup,
        ),
        ContextBreakdown.fromJson,
        what: 'context breakdown',
      );

  // -------------------------------------------------------------- turns

  /// Sends a user turn; returns the gateway's status (`streaming`,
  /// `queued`, ...). [submissionId] names this turn for the gateway, which
  /// Hermes 0.23 requires; the same id on a resend lets it tell a retry from
  /// a new turn. [interrupted] marks a turn sent right after a stop.
  Future<String> submitPrompt({
    required String runtimeId,
    required String profile,
    required String text,
    required String submissionId,
    bool interrupted = false,
  }) async {
    try {
      final res = await _client.call(HermesMethods.promptSubmit, {
        'session_id': runtimeId,
        'profile': profile,
        'text': text,
        'submission_id': submissionId,
        if (interrupted) 'interrupted': true,
      }, HermesTimeouts.rpcSubmit);
      return res['status']?.toString() ?? '';
    } on ServerFailure catch (e) {
      if (e.rpcCode != HermesProtocol.errSessionBusy) rethrow;
      final data = e.data;
      throw SessionBusyFailure(
        e.message,
        reason: data is Map ? data['reason']?.toString() : null,
        data: data,
      );
    }
  }

  /// Stops the running turn. On Hermes 0.23 the stop names the run it
  /// stops (`execution_generation`; without it: `stale_generation`).
  Future<void> interrupt(String runtimeId) =>
      _client.call(HermesMethods.sessionInterrupt, {
        ..._client.sessionScope(runtimeId),
        'execution_generation': ?_client.executionGeneration(runtimeId),
      });

  /// [_resumed], recording for the session its bot ([profile]), this
  /// socket's subscription and the run the gateway names.
  SessionResume _opened(String profile, Map<String, dynamic> res) {
    final resume = _resumed(res);
    _client
      ..noteSessionOpened(
        resume.sessionId,
        profile: profile,
        subscriptionId: res['subscription_id']?.toString(),
      )
      ..noteExecutionGeneration(
        resume.sessionId,
        const LooseIntOrNull().fromJson(res['execution_generation']),
      );
    // Hermes 0.23's approvals and clarify questions still open: shown as
    // the session opens, also one this app never watched before.
    if (res.containsKey('prompts')) {
      _client.requests.replayPrompts(resume.sessionId, res['prompts']);
    }
    return resume;
  }

  static SessionResume _resumed(Map<String, dynamic> res) {
    final resume = parseObject(res, SessionResume.fromJson, what: 'session');
    if (resume.sessionId.isEmpty) {
      throw const ProtocolFailure('the gateway answered without a session id');
    }
    return resume;
  }
}

/// [op] against a REST route an older gateway may lack: its 404 is a
/// [NotSupportedFailure].
Future<T> _optionalRoute<T>(String what, Future<T> Function() op) async {
  try {
    return await op();
  } on ServerFailure catch (e) {
    if (e.httpStatus != HermesHttpStatus.notFound) rethrow;
    throw NotSupportedFailure('$what is not supported by this gateway');
  }
}
