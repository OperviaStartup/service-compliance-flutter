import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:service_compliance/core/network/api_client.dart';
import 'package:service_compliance/features/authentication/data/auth_repository.dart';
import 'package:service_compliance/features/compliance/data/case_activity_repository.dart';
import 'package:service_compliance/features/compliance/data/compliance_review_repository.dart';
import 'package:service_compliance/features/compliance/presentation/case_history_page.dart';
import 'package:service_compliance/features/compliance/presentation/case_observations_page.dart';

http.Response jsonResponse(Object value, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(value)), status);

Future<(ApiClient, AuthRepository)> connect(
  Future<http.Response> Function(http.Request) handler,
) async {
  final api = ApiClient(
    baseUrl: 'https://example.test',
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return jsonResponse({
          'token': 'test-access',
          'refreshToken': 'test-refresh',
          'email': 'test@example.test',
          'fullName': 'Supervisor',
          'role': 'SUPERVISOR',
        });
      }
      expect(request.headers['authorization'], 'Bearer test-access');
      return handler(request);
    }),
  );
  addTearDown(api.close);
  final auth = AuthRepository(api);
  await auth.signIn('test@example.test', 'demo');
  return (api, auth);
}

void main() {
  testWidgets(
    'el historial carga otra página y conserva el resultado original',
    (tester) async {
      const cursor = 'opaque+cursor/a?=';
      final responses = await tester.runAsync(
        () => connect((request) async {
          expect(request.url.path, '/api/v1/compliance-cases/19/timeline');
          final previous = request.url.queryParameters['cursor'];
          final second = previous != null;
          if (second) expect(previous, cursor);
          return jsonResponse({
            'hasMore': !second,
            'nextCursor': second ? null : cursor,
            'items': [
              {
                'eventId': second ? 'result-2' : 'result-1',
                'eventType': 'COMPLIANCE_RESULT_RECORDED',
                'occurredAt': '2026-12-03T10:00:00Z',
                'actor': {'kind': 'USER', 'userId': 3},
                'attributes': {
                  'outcome': second ? 'COMPLIANT' : 'NON_COMPLIANT',
                  'decisionVersion': second ? 2 : 1,
                },
              },
            ],
          });
        }),
      );
      final (api, auth) = responses!;
      await tester.pumpWidget(
        MaterialApp(
          home: CaseHistoryPage(
            caseId: 19,
            caseTitle: 'Limpieza de recepción',
            repository: CaseActivityRepository(api, auth),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('No conforme · Versión 1'), findsOneWidget);
      await tester.tap(find.text('Cargar más eventos'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Conforme · Versión 2'), findsOneWidget);
      expect(find.textContaining('No conforme · Versión 1'), findsOneWidget);
      expect(find.text('Cargar más eventos'), findsNothing);
    },
  );

  testWidgets('registra la observación y conserva su revisión al corregirla', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final saved = <Map<String, Object?>>[];
    final responses = await tester.runAsync(
      () => connect((request) async {
        const path = '/api/v1/compliance-cases/19/observations';
        if (request.method == 'GET') {
          expect(request.url.path, path);
          return jsonResponse(saved);
        }
        final body = jsonDecode(request.body) as Map<String, Object?>;
        final amended = saved.isNotEmpty;
        expect(
          request.url.path,
          amended ? '/api/v1/client-observations/21/amendments' : path,
        );
        expect(body['origin'], 'PHONE');
        expect(body['observedDate'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
        if (amended) {
          expect(body['expectedRevision'], 1);
          expect(body['reason'], 'Precisar ubicación');
        } else {
          expect(body.containsKey('expectedRevision'), isFalse);
        }
        final item = <String, Object?>{
          ...body,
          'id': amended ? 22 : 21,
          'caseId': 19,
          'seriesId': 'test-series',
          'revision': amended ? 2 : 1,
          'recordedAt': '2026-12-03T10:00:00Z',
          if (amended) 'amendmentReason': body['reason'],
        };
        saved.add(item);
        return jsonResponse(item, 201);
      }),
    );
    final (api, auth) = responses!;
    await tester.pumpWidget(
      MaterialApp(
        home: CaseObservationsPage(
          caseId: 19,
          caseTitle: 'Limpieza de recepción',
          canEvaluate: true,
          repository: CaseActivityRepository(api, auth),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar observación'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Origen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teléfono').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Elegir fecha observada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seleccionar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Piso todavía húmedo');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(saved, hasLength(1));
    await tester.tap(find.text('Corregir'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'Piso de recepción húmedo',
    );
    await tester.enterText(
      find.byType(TextFormField).last,
      'Precisar ubicación',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(saved, hasLength(2));
    expect(find.text('Piso todavía húmedo'), findsOneWidget);
    expect(find.text('Piso de recepción húmedo'), findsOneWidget);
    expect(find.text('Corregir'), findsOneWidget);
  });

  test('la reevaluación usa el identificador de la observación y la versión del caso', () async {
    final (api, auth) = await connect((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/client-observations/22/reevaluations');
      final body = jsonDecode(request.body) as Map<String, Object?>;
      expect(body['outcome'], 'NON_COMPLIANT');
      expect(body['expectedCaseVersion'], 2);
      expect(body['reviewVersion'], 'execution-21-v4');
      expect(body.containsKey('reevaluationReason'), isFalse);
      return jsonResponse({'caseVersion': 3, 'sourceObservationId': 22}, 201);
    });
    await ComplianceReviewRepository(api, auth).evaluate(
      const ComplianceReview(
        obligation: {},
        execution: {'id': 21},
        evidence: [],
        exceptions: [],
        missingInformation: [],
        reviewVersion: 'execution-21-v4',
        caseId: 19,
        caseVersion: 2,
        complete: true,
        decision: {},
      ),
      criterionPassed: false,
      exceptionsAccepted: {},
      explanation: 'Hallazgo confirmado.',
      reevaluationReason: '',
      observationId: 22,
    );
  });
}
