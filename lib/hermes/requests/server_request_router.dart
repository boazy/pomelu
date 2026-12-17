import 'dart:async';

import '../hermes_constants.dart';
import '../hermes_log.dart';
import '../models/json_converters.dart';
import '../rpc/json_rpc_client.dart';
import '../rpc/json_rpc_error.dart';
import 'server_request.dart';

/// Requests the app shows and answers from a card.
const Set<String> _interactive = {'clarify', 'approval', 'sudo', 'secret'};

/// One-string prompts the app does not show; answered "skipped".
const Set<String> _skipped = {
  'vault.unlock_prompt',
  'vault.save_login',
  'vault.code',
  'display.install.sudo',
};

/// Desktop window bridges; answered [HermesProtocol.errNotShown].
const Set<String> _notShown = {
  'terminal.read',
  'preview.read',
  'window.read',
  'preview.act',
  'tour',
  'setup_beat',
  'theme.apply',
  'theme.pick',
};

/// Where an open request came from, and so how it is answered.
sealed class _Origin {
  const _Origin();
}

/// A JSON-RPC request frame: answered by a response with [wireId] (a number
/// must be answered with the number).
final class _Frame extends _Origin {
  const _Frame(this.wireId);
  final Object wireId;
}

/// A Hermes 0.23 shared prompt (`approval.request` / `clarify.request`):
/// answered by `approval.respond` / `clarify.respond` naming the run it
/// waits in.
final class _Prompt extends _Origin {
  const _Prompt(this.generation);
  final int generation;
}

/// Holds the questions the agent is blocked on and answers the gateway.
///
/// Two kinds arrive. Request frames (sudo, secret, a classic-CLI clarify
/// batch): every method the gateway may send is taken over, as an unanswered
/// one blocks the agent until its deadline. Shared prompts (Hermes 0.23's
/// approvals and clarify questions): events any viewer of the session may
/// answer. A request lives until answered, withdrawn ([cancel]) or no longer
/// listed by a reconnect or resume snapshot ([replay], [replayPrompts]). An
/// answer on a dead socket fails and leaves it open: the gateway re-delivers
/// it after the reconnect.
class ServerRequestRouter {
  /// An empty router; [attach] it to the connection's RPC client.
  /// [answerTimeout] bounds a shared prompt's answer call.
  ServerRequestRouter({
    HermesLog? log,
    this._answerTimeout = HermesTimeouts.rpc,
  }) : _log = log ?? discardLog;
  final HermesLog _log;
  final Duration _answerTimeout;
  late final JsonRpcClient _rpc;
  Map<String, dynamic> Function(String sessionId) _scope = _bareScope;
  bool Function() _online = _alwaysOnline;

  static Map<String, dynamic> _bareScope(String sessionId) => {
    'session_id': sessionId,
  };
  static bool _alwaysOnline() => true;

  /// Open requests by id, oldest first.
  final Map<String, ({ServerRequest request, _Origin origin})> _open = {};

  /// Shared prompts the gateway said are no longer open (`*.settled`, a
  /// snapshot without them), newest last: an answer that failed brings
  /// back only a prompt not among them.
  final Set<String> _gone = {};
  static const int _goneMax = 256;

  /// Shared prompts answered and not yet acknowledged: prompt id → session.
  final Map<String, String> _answering = {};
  final _changes = StreamController<void>.broadcast(sync: true);
  final _arrivals = StreamController<ServerRequest>.broadcast();
  final _closed = StreamController<String>.broadcast();

  /// Takes over every request method the gateway may send on [rpc]. A
  /// shared prompt's answer names its session with [scope] (the bot that
  /// owns it) and goes out only while [online].
  void attach(
    JsonRpcClient rpc, {
    Map<String, dynamic> Function(String sessionId)? scope,
    bool Function()? online,
  }) {
    _rpc = rpc;
    if (scope != null) _scope = scope;
    if (online != null) _online = online;
    for (final method in {..._interactive, ..._skipped, ..._notShown}) {
      rpc.registerDeferredHandler(
        method,
        (id, params) => _accept(id, method, params, replayed: false),
      );
    }
  }

  Stream<ServerRequest> get arrivals => _arrivals.stream;

  Stream<String> get closed => _closed.stream;

  /// The oldest open request of [sessionId], or null.
  ServerRequest? pendingFor(String sessionId) {
    for (final e in _open.values) {
      if (e.request.sessionId == sessionId) return e.request;
    }
    return null;
  }

  /// [pendingFor] now and on each change.
  Stream<ServerRequest?> watch(String sessionId) {
    late final StreamController<ServerRequest?> out;
    StreamSubscription<void>? sub;
    out = StreamController<ServerRequest?>(
      onListen: () {
        out.add(pendingFor(sessionId));
        sub = _changes.stream.listen(
          (_) => out.add(pendingFor(sessionId)),
          onDone: () => unawaited(out.close()),
        );
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream.distinct();
  }

  // Each answer returns whether the question is settled: false only when
  // the socket is down. One already closed (a double tap) counts as settled.

  /// Answers a clarify request (qid → answer, null = skipped).
  bool answerClarify(String id, Map<String, String?> answers) =>
      _answer<ClarifyRequest>(id, {'answers': answers});

  /// Cancels a clarify request. A shared prompt has no cancel: it is
  /// skipped.
  bool cancelClarify(String id) => _answer<ClarifyRequest>(id, const {});

  /// Answers an approval with one of its choices.
  bool answerApproval(String id, String choice) =>
      _answer<ApprovalRequest>(id, {'choice': choice});

  /// Answers a masked-input request; empty means skipped.
  bool answerInput(String id, String value) =>
      _answer<InputRequest>(id, {'value': value});

  bool _answer<T extends ServerRequest>(String id, Map<String, Object?> res) {
    final open = _open[id];
    if (open == null || open.request is! T) return true;
    switch (open.origin) {
      case _Frame(:final wireId):
        if (!_reply(_rpc.tryRespond(wireId, res), id)) return false;
      case _Prompt(:final generation):
        if (!_online()) return false;
        _respondPrompt(open.request, generation, res);
    }
    _close(id);
    return true;
  }

  /// Sends a shared prompt's answer. The card goes at once; until the
  /// gateway acknowledges, nothing is settled: any failure (a frame that
  /// never left, a refusal, no answer in time) puts the question back,
  /// unless the gateway said meanwhile that it is no longer open. A
  /// refused one that is in fact gone leaves with the next `*.settled` or
  /// snapshot.
  void _respondPrompt(
    ServerRequest request,
    int generation,
    Map<String, Object?> res,
  ) {
    final (method, answer) = switch (request) {
      ClarifyRequest(:final questions) => (
        HermesMethods.clarifyRespond,
        <String, Object?>{
          // One question per prompt; skipped (or cancelled) is "".
          'answer':
              (res['answers'] as Map<String, String?>?)?[questions.first.qid] ??
              '',
        },
      ),
      ApprovalRequest() => (
        HermesMethods.approvalRespond,
        <String, Object?>{'choice': res['choice']},
      ),
      InputRequest() => throw StateError('no shared input prompt'),
    };
    final open = _open[request.id];
    _gone.remove(request.id);
    _answering[request.id] = request.sessionId;
    unawaited(
      _rpc
          .callMap(method, {
            ..._scope(request.sessionId),
            'execution_generation': generation,
            'prompt_id': request.id,
            ...answer,
          }, _answerTimeout)
          .whenComplete(() => _answering.remove(request.id))
          .then<void>(
            (_) {},
            onError: (Object e) {
              _log('$method for ${request.id} failed', e);
              if (open == null || _gone.contains(request.id)) return;
              if (_open.containsKey(request.id) || _changes.isClosed) return;
              _open[request.id] = open;
              _changes.add(null);
            },
          ),
    );
  }

  void _noteGone(String id) {
    _gone
      ..remove(id)
      ..add(id);
    if (_gone.length > _goneMax) _gone.remove(_gone.first);
  }

  /// The gateway withdrew request [id] (`request.cancel`), or settled the
  /// shared prompt [id] (`*.settled`).
  void cancel(String id) {
    _noteGone(id);
    _close(id);
  }

  /// Makes the open request frames of [sessionId] match a reconnect
  /// snapshot (`open_requests`): listed ones open as if just arrived, the
  /// rest go. Shared prompts are [replayPrompts]'.
  void replay(String sessionId, Object? entries) {
    final listed = <String>{};
    for (final entry in entries is List ? entries : const []) {
      if (entry is! Map) continue;
      final Object? id = entry['id'];
      final Object? method = entry['method'];
      final Object? params = entry['params'];
      if (id == null || method is! String) continue;
      _accept(
        id,
        method,
        params is Map<String, dynamic> ? params : const {},
        replayed: true,
      );
      if (_open.containsKey('$id')) listed.add('$id');
    }
    _closeWhere(
      (r, origin) =>
          origin is _Frame &&
          r.sessionId == sessionId &&
          !listed.contains(r.id),
    );
  }

  /// A shared prompt of [sessionId] (an `approval.request` or
  /// `clarify.request` payload). [replayed]: seen before (an event replay),
  /// so it does not ring again.
  void acceptPrompt(
    String sessionId,
    Map<String, dynamic> prompt, {
    bool replayed = false,
  }) {
    const text = LooseString();
    final id = text.fromJson(prompt['prompt_id']);
    final generation = const LooseIntOrNull().fromJson(
      prompt['execution_generation'],
    );
    if (id.isEmpty || sessionId.isEmpty || generation == null) return;
    // Seen open again (a replay while its answer is on the way).
    _gone.remove(id);
    final request = switch (text.fromJson(prompt['kind'])) {
      // `choices` lists what this approval offers (`always` only when the
      // gateway allows it).
      'approval' => ServerRequest.parse(id, 'approval', {
        ...prompt,
        'session_id': sessionId,
      }),
      'clarify' => ServerRequest.parse(id, 'clarify', {
        'session_id': sessionId,
        'questions': [
          {
            'qid': id,
            'question': prompt['question'],
            'choices': prompt['choices'],
            'multi_select': prompt['multi_select'],
          },
        ],
      }),
      _ => null,
    };
    if (request == null) {
      _log('shared prompt $id cannot be shown');
      return;
    }
    final isNew = !_open.containsKey(id);
    _open[id] = (request: request, origin: _Prompt(generation));
    _changes.add(null);
    if (isNew && !replayed) _arrivals.add(request);
  }

  /// Makes the shared prompts of [sessionId] match a snapshot (a
  /// `session.resume`'s `prompts`): listed ones open, as seen before; the
  /// rest go.
  void replayPrompts(String sessionId, Object? prompts) {
    final listed = <String>{};
    for (final p in prompts is List ? prompts : const []) {
      if (p is! Map<String, dynamic>) continue;
      acceptPrompt(sessionId, p, replayed: true);
      final id = const LooseString().fromJson(p['prompt_id']);
      if (_open.containsKey(id)) listed.add(id);
    }
    final gone = [
      for (final e in _open.values)
        if (e.origin is _Prompt &&
            e.request.sessionId == sessionId &&
            !listed.contains(e.request.id))
          e.request.id,
      // An answer on its way that the snapshot no longer lists has landed.
      for (final e in _answering.entries)
        if (e.value == sessionId && !listed.contains(e.key)) e.key,
    ];
    gone.forEach(cancel);
  }

  /// Forgets requests of sessions outside [sessions]: a new connection only
  /// replays the watched ones.
  void retainSessions(Set<String> sessions) =>
      _closeWhere((r, _) => !sessions.contains(r.sessionId));

  /// Drops every open request and closes the streams.
  Future<void> dispose() async {
    _open.clear();
    await _changes.close();
    await _arrivals.close();
    await _closed.close();
  }

  void _accept(
    Object rawId,
    String method,
    Map<String, dynamic> params, {
    required bool replayed,
  }) {
    final id = '$rawId';
    if (_skipped.contains(method)) {
      _reply(_rpc.tryRespond(rawId, const {'value': ''}), id);
      return;
    }
    final request = _interactive.contains(method)
        ? ServerRequest.parse(id, method, params)
        : null;
    if (request == null) {
      final error = _notShown.contains(method)
          ? const JsonRpcError(
              code: HermesProtocol.errNotShown,
              message: 'This client does not show this request.',
            )
          : _interactive.contains(method)
          ? const JsonRpcError(
              code: HermesProtocol.errInvalidParams,
              message: 'request cannot be shown',
            )
          : JsonRpcError(
              code: HermesProtocol.errMethodNotFound,
              message: 'Method not found: $method',
            );
      _reply(_rpc.tryRespondError(rawId, error), id);
      return;
    }
    final isNew = !_open.containsKey(id);
    _open[id] = (request: request, origin: _Frame(rawId));
    _changes.add(null);
    if (isNew && !replayed) _arrivals.add(request);
  }

  bool _reply(bool sent, String id) {
    if (!sent) _log('could not reply to $id');
    return sent;
  }

  void _closeWhere(bool Function(ServerRequest r, _Origin origin) test) => [
    for (final e in _open.values)
      if (test(e.request, e.origin)) e.request.id,
  ].forEach(_close);

  void _close(String id) {
    if (_open.remove(id) == null) return;
    _changes.add(null);
    _closed.add(id);
  }
}
