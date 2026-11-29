import 'dart:async';
import 'package:http/http.dart' as http;

/// HTTPS API transport for public YouTube metadata, not a TLS interception proxy.
/// Credentials for unrelated providers must never pass through this client.
class ScrapingAntClient extends http.BaseClient {
  ScrapingAntClient(this.apiKey, {http.Client? client})
    : _client = client ?? http.Client();

  final String apiKey;
  final http.Client _client;
  bool _closed = false;
  // The free plan permits one active request across all search/resolver clients.
  static Future<void> _tail = Future.value();
  static DateTime? _unavailableUntil;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final host = request.url.host;
    if (request.url.scheme != 'https' ||
        !(host == 'youtube.com' ||
            host.endsWith('.youtube.com') ||
            host == 'youtubei.googleapis.com')) {
      throw const ScrapingAntException(
        'Only public YouTube metadata is supported',
      );
    }
    if (request.headers.keys.any(
      (name) => [
        'authorization',
        'x-api-key',
        'x-rapidapi-key',
        'proxy-authorization',
      ].contains(name.toLowerCase()),
    )) {
      throw const ScrapingAntException(
        'Provider credentials cannot be forwarded',
      );
    }
    final previous = _tail;
    final finished = Completer<void>();
    _tail = finished.future;
    try {
      await previous;
      if (_closed) throw const ScrapingAntException('Request cancelled');
      if (apiKey.trim().isEmpty) {
        throw const ScrapingAntException('Proxy key is missing');
      }
      if (_unavailableUntil?.isAfter(DateTime.now()) ?? false) {
        throw const ScrapingAntException('Proxy subscription is unavailable');
      }
      final gateway = http.Request(
        request.method,
        Uri.https('api.scrapingant.com', '/v2/general', {
          'url': request.url.toString(),
          'browser': 'false',
          'timeout': '15',
        }),
      );
      gateway.headers['x-api-key'] = apiKey;
      for (final entry in request.headers.entries) {
        if (![
          'host',
          'content-length',
          'accept-encoding',
          'connection',
        ].contains(entry.key.toLowerCase())) {
          gateway.headers['ant-${entry.key}'] = entry.value;
        }
      }
      gateway.bodyBytes = await request.finalize().toBytes();
      final response = await _client
          .send(gateway)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        if ([403, 422].contains(response.statusCode)) {
          _unavailableUntil = DateTime.now().add(const Duration(minutes: 5));
        }
        // Do not include gateway URLs, headers, or raw provider messages in errors.
        throw ScrapingAntException(
          'Proxy request failed',
          status: response.statusCode,
        );
      }
      final targetStatus = int.tryParse(
        response.headers['ant-page-status-code'] ?? '',
      );
      if (targetStatus == null) {
        throw const ScrapingAntException('Proxy omitted the target status');
      }
      final headers = <String, String>{};
      for (final entry in response.headers.entries) {
        const prefix = 'ant-original-header-';
        if (entry.key.startsWith(prefix)) {
          headers[entry.key.substring(prefix.length)] = entry.value;
        }
      }
      // Metadata bytes are returned decoded by the API, not gzip transfer bytes.
      headers.remove('content-encoding');
      headers.remove('transfer-encoding');
      headers['content-length'] = '${response.bodyBytes.length}';
      headers['content-type'] =
          '${(headers['content-type'] ?? 'application/json').split(';').first}; charset=utf-8';
      return http.StreamedResponse(
        Stream.value(response.bodyBytes),
        targetStatus,
        headers: headers,
        contentLength: response.bodyBytes.length,
        request: request,
      );
    } on TimeoutException {
      close();
      throw const ScrapingAntException('Proxy request timed out');
    } on ScrapingAntException {
      rethrow;
    } catch (_) {
      throw const ScrapingAntException('Proxy connection failed');
    } finally {
      finished.complete();
    }
  }

  @override
  void close() {
    _closed = true;
    _client.close();
  }
}

class ScrapingAntException implements Exception {
  const ScrapingAntException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() =>
      'ScrapingAnt: $message${status == null ? '' : ' ($status)'}';
}
