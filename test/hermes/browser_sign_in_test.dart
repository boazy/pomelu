import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hermes/hermes/auth/browser_sign_in.dart';
import 'package:hermes/hermes/hermes_failure.dart';

/// What the gateway was asked to sign in for.
typedef _Asked = ({String challenge, Uri redirect, String state});

/// The browser's GET of [uri]; its status code.
Future<int> _visit(Uri uri) async {
  final client = HttpClient();
  try {
    final response = await (await client.getUrl(uri)).close();
    await response.drain<void>();
    return response.statusCode;
  } finally {
    client.close(force: true);
  }
}

Uri _back(_Asked asked, Map<String, String> query) =>
    asked.redirect.replace(queryParameters: query);

void main() {
  /// Runs one sign-in; [browser] plays the browser once the page "opens".
  Future<BrowserGrant> signIn(
    Future<void> Function(_Asked asked) browser, {
    bool opens = true,
    Duration timeout = const Duration(seconds: 10),
    void Function(BrowserSignIn attempt)? started,
  }) {
    late _Asked asked;
    final attempt = BrowserSignIn(
      timeout: timeout,
      open: (_) async {
        if (opens) unawaited(browser(asked));
        return opens;
      },
    );
    started?.call(attempt);
    return attempt.authorize(({
      required codeChallenge,
      required redirectUri,
      required state,
    }) {
      asked = (challenge: codeChallenge, redirect: redirectUri, state: state);
      return Uri.parse('https://gw.example/auth/native/authorize');
    });
  }

  test('the code that comes back with our state is redeemed with the '
      'verifier of the challenge sent', () async {
    late _Asked seen;
    final statuses = <int>[];
    final grant = await signIn((asked) async {
      seen = asked;
      // Someone else's request first: turned away, the wait goes on.
      statuses.add(
        await _visit(_back(asked, {'code': 'forged', 'state': 'guess'})),
      );
      statuses.add(
        await _visit(_back(asked, {'code': 'gw-code', 'state': asked.state})),
      );
    });
    expect(grant.code, 'gw-code');
    expect(BrowserSignIn.challengeFor(grant.codeVerifier), seen.challenge);
    expect(grant.codeVerifier, hasLength(43));
    expect(statuses, [HttpStatus.notFound, HttpStatus.ok]);
    expect(seen.redirect.host, '127.0.0.1');
    expect(seen.redirect.scheme, 'http');
    // The listener is gone once the code is in.
    await expectLater(_visit(seen.redirect), throwsA(isA<SocketException>()));
  });

  test('S256 is unpadded base64url of the SHA-256 of the verifier', () {
    // Computed separately with Python's hashlib, as Hermes' own _s256 does.
    expect(
      BrowserSignIn.challengeFor('dBjftJeZ4CVP-mJ0kv3PhSiRq9ASR2oyUhwmo6RgPgk'),
      'wyUMmgsmcDQE192Pi6GUBc6s2ki7SMnL6hS0JwLakis',
    );
  });

  test('an error instead of a code fails the sign-in', () async {
    await expectLater(
      signIn(
        (asked) => _visit(
          _back(asked, {'error': 'access_denied', 'state': asked.state}),
        ),
      ),
      throwsA(
        isA<BrowserSignInFailure>().having(
          (f) => f.problem,
          'problem',
          BrowserSignInProblem.refused,
        ),
      ),
    );
  });

  test('no browser to open the page', () async {
    await expectLater(
      signIn((_) async {}, opens: false),
      throwsA(
        isA<BrowserSignInFailure>().having(
          (f) => f.problem,
          'problem',
          BrowserSignInProblem.noBrowser,
        ),
      ),
    );
  });

  test('a browser that never comes back times out', () async {
    await expectLater(
      signIn((_) async {}, timeout: const Duration(milliseconds: 200)),
      throwsA(
        isA<BrowserSignInFailure>().having(
          (f) => f.problem,
          'problem',
          BrowserSignInProblem.timedOut,
        ),
      ),
    );
  });

  test('cancel stops the wait', () async {
    late BrowserSignIn attempt;
    final pending = signIn((_) async {}, started: (a) => attempt = a);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await attempt.cancel();
    await expectLater(pending, throwsA(isA<CancelledFailure>()));
  });
}
