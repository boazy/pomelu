import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../hermes_failure.dart';

/// Opens [url] in a browser; false when nothing could.
typedef UrlOpener = Future<bool> Function(Uri url);

/// The gateway's sign-in page for one attempt: a PKCE [codeChallenge] (S256),
/// the loopback [redirectUri] and the [state] the browser must bring back.
typedef AuthorizeUrl = Uri Function({
  required String codeChallenge,
  required Uri redirectUri,
  required String state,
});

/// A one-time code from the browser and the PKCE verifier that redeems it.
typedef BrowserGrant = ({String code, String codeVerifier});

/// One sign-in through the system browser (RFC 8252, with PKCE).
///
/// The gateway's own page takes the password (or the browser's password
/// manager fills it), so the app never sees it. The page sends the browser
/// to a listener on `127.0.0.1` that lives for this attempt only; the code
/// it brings is worth nothing without the verifier kept here, and a request
/// without this attempt's `state` is turned away.
class BrowserSignIn {
  /// An attempt that opens pages with [open] and waits at most [timeout]
  /// for the browser to come back. With [returnTo] (an app link) the page
  /// the browser lands on hands the user back to the app at once, with a
  /// link to tap where the browser asks first.
  BrowserSignIn({
    required this._open,
    this._timeout = const Duration(minutes: 10),
    this._returnTo,
    Random? random,
  }) : _random = random ?? Random.secure();

  final UrlOpener _open;
  final Duration _timeout;
  final Uri? _returnTo;
  final Random _random;
  HttpServer? _server;
  bool _cancelled = false;

  /// The page the browser lands on at the listener.
  String get _donePage {
    final back = _returnTo;
    if (back == null) return _page('Signed in', 'Return to Pomelu.');
    final href = const HtmlEscape(HtmlEscapeMode.attribute)
        .convert(back.toString());
    return _page(
      'Signed in',
      '<a href="$href">Return to Pomelu</a>',
      script: 'location.replace(${jsonEncode(back.toString())});',
    );
  }

  static final String _failedPage = _page(
    'Sign-in failed',
    'Return to Pomelu and try again.',
  );

  static String _page(String title, String body, {String? script}) =>
      '<!doctype html><html><head><meta charset="utf-8">'
      ' <meta name="viewport" content="width=device-width,initial-scale=1">'
      ' <title>Pomelu</title></head>'
      ' <body style="font-family:sans-serif;margin:2em">'
      ' <h1>$title</h1><p>$body</p>'
      '${script == null ? '' : ' <script>$script</script>'}'
      ' </body></html>';

  /// Opens [authorizeUrl] and waits for the browser to bring a code back.
  ///
  /// Throws [BrowserSignInFailure] when no browser opens, when it does not
  /// come back within the timeout or comes back with an error, and
  /// [CancelledFailure] after [cancel].
  Future<BrowserGrant> authorize(AuthorizeUrl authorizeUrl) async {
    final verifier = _randomToken();
    final state = _randomToken();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    try {
      if (_cancelled) throw const CancelledFailure();
      final redirect = Uri(
        scheme: 'http',
        host: InternetAddress.loopbackIPv4.address,
        port: server.port,
        path: '/callback',
      );
      final page = authorizeUrl(
        codeChallenge: challengeFor(verifier),
        redirectUri: redirect,
        state: state,
      );
      if (!await _open(page)) {
        throw const BrowserSignInFailure(BrowserSignInProblem.noBrowser);
      }
      await for (final request in server.timeout(_timeout)) {
        final query = request.uri.queryParameters;
        if (request.uri.path != redirect.path || query['state'] != state) {
          // A favicon, a stale tab or someone else's request: not ours.
          await _answer(request, HttpStatus.notFound, null);
          continue;
        }
        final code = query['code'] ?? '';
        if (query.containsKey('error') || code.isEmpty) {
          await _answer(request, HttpStatus.ok, _failedPage);
          throw const BrowserSignInFailure(BrowserSignInProblem.refused);
        }
        await _answer(request, HttpStatus.ok, _donePage);
        return (code: code, codeVerifier: verifier);
      }
      throw const CancelledFailure();
    } on TimeoutException {
      throw const BrowserSignInFailure(BrowserSignInProblem.timedOut);
    } finally {
      _server = null;
      await server.close(force: true);
    }
  }

  /// Stops waiting; [authorize] throws [CancelledFailure].
  Future<void> cancel() async {
    _cancelled = true;
    await _server?.close(force: true);
  }

  /// RFC 7636 S256: base64url(sha256(ascii(verifier))) without padding.
  static String challengeFor(String verifier) =>
      _unpadded(sha256.convert(ascii.encode(verifier)).bytes);

  /// 32 random bytes as 43 base64url characters (RFC 7636 §4.1).
  String _randomToken() =>
      _unpadded(List<int>.generate(32, (_) => _random.nextInt(256)));

  static String _unpadded(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static Future<void> _answer(
    HttpRequest request,
    int status,
    String? html,
  ) async {
    final response = request.response
      ..statusCode = status
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    if (html != null) {
      response
        ..headers.contentType = ContentType.html
        ..write(html);
    }
    await response.close();
  }
}
