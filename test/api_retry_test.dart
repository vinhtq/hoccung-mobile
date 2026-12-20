import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoccung/api/client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('a dropped connection is tried 3 times, then reported with the next call', () async {
    final calls = <String>[];
    var fail = true;
    final api = ApiClient(
      httpClient: MockClient((req) async {
        calls.add('${req.method} ${req.url.path}');
        if (req.url.path.endsWith('/client-errors')) {
          final sent = jsonDecode(req.body) as List;
          expect(sent.single['code'], 'network');
          expect(sent.single['attempts'], 3);
          expect(sent.single['where'], 'GET /budget');
          return http.Response('', 204);
        }
        if (fail) throw http.ClientException('Connection closed before full header was received');
        return http.Response('[]', 200);
      }),
    )..token = 't';

    await expectLater(api.get('/budget'), throwsA(isA<ApiError>().having((e) => e.code, 'code', 'network')));
    expect(calls, List.filled(3, 'GET /v1/budget'));

    fail = false;
    calls.clear();
    await api.get('/homework');
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['GET /v1/homework', 'POST /v1/client-errors']);
  });

  test('a 502 from the gateway is retried; a 4xx is not', () async {
    var n = 0;
    final api = ApiClient(
      httpClient: MockClient((req) async {
        n++;
        if (req.url.path.endsWith('/a')) {
          return http.Response(n < 2 ? 'bad gateway' : '{"ok":true}', n < 2 ? 502 : 200);
        }
        return http.Response('{"detail":"item_not_found"}', 404);
      }),
    );
    expect(await api.get('/a'), {'ok': true});
    n = 0;
    await expectLater(
      api.get('/b'),
      throwsA(isA<ApiError>().having((e) => e.code, 'code', 'item_not_found')),
    );
    expect(n, 1);
  });
}
