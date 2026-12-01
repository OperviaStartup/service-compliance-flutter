import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:service_compliance/core/network/api_client.dart';
import 'package:service_compliance/features/authentication/data/auth_repository.dart';

http.Response session(int version) => http.Response(
  jsonEncode({
    'token': 'access-$version',
    'refreshToken': 'refresh-$version',
    'fullName': 'Test Supervisor',
    'email': 'supervisor@example.test',
    'role': 'SUPERVISOR',
  }),
  200,
);

void main() {
  test('dos respuestas 401 comparten la rotación del token', () async {
    final bothRejected = Completer<void>();
    var rejections = 0;
    var refreshes = 0;
    final api = ApiClient(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/login':
            return session(1);
          case '/api/v1/auth/refresh':
            refreshes++;
            expect(jsonDecode(request.body), {'refreshToken': 'refresh-1'});
            await bothRejected.future;
            return session(2);
          case '/api/v1/auth/logout':
            expect(jsonDecode(request.body), {'refreshToken': 'refresh-2'});
            return http.Response('', 204);
          default:
            if (request.headers['authorization'] == 'Bearer access-2') {
              return http.Response('{"ok":true}', 200);
            }
            expect(request.headers['authorization'], 'Bearer access-1');
            if (++rejections == 2) bothRejected.complete();
            return http.Response('{}', 401);
        }
      }),
    );
    addTearDown(api.close);
    final repository = AuthRepository(api);
    final first = await repository.signIn('supervisor@example.test', 'test');
    final results = await Future.wait([
      repository.authorized((token) => api.get('/first', token: token)),
      repository.authorized((token) => api.get('/second', token: token)),
    ]);
    expect(results, [
      {'ok': true},
      {'ok': true},
    ]);
    expect(refreshes, 1);
    await repository.signOut(first);
    await expectLater(
      repository.authorized((_) async {}),
      throwsA(isA<ApiException>()),
    );
  });

  test(
    'una sesión revocada se invalida y no se reintenta la consulta',
    () async {
      var requests = 0;
      var expired = 0;
      final api = ApiClient(
        baseUrl: 'https://example.test',
        client: MockClient((request) async {
          if (request.url.path.endsWith('/login')) return session(1);
          requests++;
          return http.Response('{}', 401);
        }),
      );
      addTearDown(api.close);
      final repository = AuthRepository(api, onExpired: () => expired++);
      await repository.signIn('supervisor@example.test', 'test');
      Future<dynamic> query() =>
          repository.authorized((token) => api.get('/data', token: token));
      await expectLater(query(), throwsA(isA<ApiException>()));
      await expectLater(query(), throwsA(isA<ApiException>()));
      expect(requests, 2);
      expect(expired, 1);
    },
  );
}
