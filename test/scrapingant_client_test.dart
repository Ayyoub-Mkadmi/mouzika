import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mouzika/backend/scrapingant_client.dart';

void main() {
  test(
    'POST body, Unicode URL and target status survive the gateway',
    () async {
      final url = Uri.https('www.youtube.com', '/youtubei/v1/search', {
        'q': 'أغنية & music',
      });
      final client = ScrapingAntClient(
        'test-key',
        client: MockClient((r) async {
          expect(r.url.queryParameters['url'], url.toString());
          expect(r.headers['x-api-key'], 'test-key');
          expect(r.headers['ant-content-type'], contains('application/json'));
          expect(r.method, 'POST');
          expect(r.body, '{"query":"music"}');
          return http.Response(
            'denied',
            200,
            headers: {'ant-page-status-code': '403'},
          );
        }),
      );
      final response = await client.post(
        url,
        headers: {'content-type': 'application/json'},
        body: '{"query":"music"}',
      );
      expect(response.statusCode, 403);
      expect(response.request!.url, url);
      client.close();
    },
  );
  test(
    'unrelated credentials and audio hosts never reach the gateway',
    () async {
      final client = ScrapingAntClient(
        'key',
        client: MockClient((_) async => throw StateError('must not send')),
      );
      await expectLater(
        client.get(
          Uri.parse('https://www.youtube.com/'),
          headers: {'x-rapidapi-key': 'secret'},
        ),
        throwsA(isA<ScrapingAntException>()),
      );
      await expectLater(
        client.get(Uri.parse('https://example.com/audio')),
        throwsA(isA<ScrapingAntException>()),
      );
      client.close();
    },
  );
  test(
    'provider errors redact body and only one request runs at a time',
    () async {
      var active = 0;
      var maximum = 0;
      final client = ScrapingAntClient(
        'secret',
        client: MockClient((_) async {
          active++;
          if (active > maximum) maximum = active;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          active--;
          return http.Response('secret', 409);
        }),
      );
      Future<void> request() async {
        try {
          await client.get(Uri.parse('https://www.youtube.com/'));
          fail('must fail');
        } on ScrapingAntException catch (e) {
          expect(e.status, 409);
          expect(e.toString(), isNot(contains('secret')));
        }
      }

      await Future.wait([request(), request()]);
      expect(maximum, 1);
      client.close();
    },
  );
}
