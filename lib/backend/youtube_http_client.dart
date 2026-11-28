import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// A custom HTTP client that tunnels every request through a public
/// proxy service.  Two **critical** fixes:
///
/// 1. **URL encoding** – the target URL is fed to the proxy gateway
///    as a single path segment, so we must *fully* encode it
///    (`Uri.encodeFull`) or spaces / Arabic letters break the request.
/// 2. **UTF‑8 decoding** – many responses omit a charset header,
///    so `http` defaults to ISO‑8859‑1. We read `bodyBytes` and decode
///    with UTF‑8 instead, which preserves Arabic / multibyte text.
///
class ProxyHttpClient extends YoutubeHttpClient {
  final String gateway;
  final http.Client _client = http.Client();

  /// Per-request timeout (prevents hanging on dead proxies).
  static const Duration _timeout = Duration(seconds: 14);

  ProxyHttpClient(this.gateway);

  /*-----------------------------------------------------------
  | helpers
  `-----------------------------------------------------------*/
  Uri _buildProxyUri(dynamic originalUrl) {
    final targetUrl = originalUrl.toString();
    // Some proxies want the URL encoded, others want it raw.
    // Uri.encodeFull handles spaces and non-ASCII safely.
    final encoded = Uri.encodeFull(targetUrl);
    return Uri.parse('$gateway$encoded');
  }

  Future<http.Response> _doGet(Uri uri, Map<String, String>? headers) {
    // Merge in a User-Agent to avoid 403s from some proxies
    final mergedHeaders = <String, String>{
      'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36',
      ...?headers,
    };
    return _client.get(uri, headers: mergedHeaders).timeout(_timeout);
  }

  /*-----------------------------------------------------------
  | YoutubeHttpClient overrides
  `-----------------------------------------------------------*/
  @override
  Future<String> getString(
    dynamic url, {
    Map<String, String>? headers,
    bool validate = true,
    bool raw = false,
  }) async {
    try {
      final response = await _doGet(_buildProxyUri(url), headers);

      if (validate && response.statusCode != 200) {
        throw Exception('Proxy request failed → HTTP ${response.statusCode}');
      }

      // ALWAYS decode manually with UTF‑8
      return utf8.decode(response.bodyBytes, allowMalformed: true);
    } catch (e) {
      throw Exception('Proxy request error: $e');
    }
  }

  // youtube_explode_dart sometimes needs the raw bytes
  @override
  Future<http.Response> get(
    dynamic url, {
    Map<String, String>? headers,
    bool validate = true,
    bool raw = false,
  }) async {
    final response = await _doGet(_buildProxyUri(url), headers);

    if (validate && response.statusCode != 200) {
      throw Exception('Proxy request failed → HTTP ${response.statusCode}');
    }

    return response;
  }

  @override
  void close() {
    _client.close();
    super.close();
  }
}
