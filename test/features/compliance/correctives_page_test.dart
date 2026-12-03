import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:service_compliance/core/network/api_client.dart';
import 'package:service_compliance/features/authentication/data/auth_repository.dart';
import 'package:service_compliance/features/compliance/data/corrective_repository.dart';
import 'package:service_compliance/features/compliance/data/case_activity_repository.dart';
import 'package:service_compliance/features/compliance/presentation/compliance_review_page.dart';
import 'package:service_compliance/features/compliance/data/compliance_review_repository.dart';

void main() {
  testWidgets('asigna y verifica una correctiva desde la revisión del caso', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late Map<String, Object?> assignment;
    late Map<String, Object?> verification;
    var state = 'ATTENTION_SUBMITTED';
    var assigned = false;
    const casePath = '/api/v1/compliance-cases/41/corrective-actions';
    const actionPath = '/api/v1/corrective-actions/74';
    http.Response respond(Object value, [int code = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(value)), code);
    Map<String, Object?> summary() => {
      'id': 74,
      'assigneeId': 3,
      'assigneeName': 'Operaria de prueba',
      'description': 'Revisar el piso de recepción',
      'targetDate': '2026-12-05',
      'state': state,
      'status': state,
    };
    final api = ApiClient(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/auth/login') {
          return respond({
            'token': 'test-token',
            'refreshToken': 'test-refresh',
            'email': 'test@example.test',
            'fullName': 'Supervisor de prueba',
            'role': 'SUPERVISOR',
          });
        }
        expect(request.headers['authorization'], 'Bearer test-token');
        switch ((request.method, request.url.path)) {
          case ('GET', '/api/v1/obligations/5/execution'):
            return respond({'id': 8});
          case ('GET', '/api/v1/compliance-reviews/executions/8'):
            return respond({
              'caseId': 41,
              'caseVersion': 1,
              'obligation': {'title': 'Limpieza de recepción'},
              'execution': {'id': 8},
              'decision': {
                'outcome': 'NON_COMPLIANT',
                'explanation': 'Quedó una zona por limpiar.',
              },
              'evidence': [],
              'exceptions': [],
              'missingInformation': [],
            });
          case ('GET', casePath):
            return respond({
              'canAssign': true,
              'assignees': [
                {'id': 3, 'name': 'Operaria de prueba'},
              ],
              'actions': [if (assigned) summary()],
            });
          case ('POST', casePath):
            assignment = (jsonDecode(request.body) as Map)
                .cast<String, Object?>();
            assigned = true;
            return respond(summary(), 201);
          case ('GET', actionPath):
            return respond({
              ...summary(),
              'version': state == 'CLOSED' ? 2 : 1,
              'events': [
                {
                  'toState': state,
                  'occurredAt': '2026-12-03T15:00:00Z',
                  if (state == 'CLOSED') 'reason': 'Prueba revisada',
                },
              ],
            });
          case ('GET', '$actionPath/attention-submissions'):
            return respond([
              {
                'submissionNumber': 1,
                'details': 'Limpieza corregida',
                'submittedAt': '2026-12-03T15:00:00Z',
                'evidence': [
                  {'id': 21},
                ],
              },
            ]);
          case ('POST', '$actionPath/verify'):
            verification = (jsonDecode(request.body) as Map)
                .cast<String, Object?>();
            state = 'CLOSED';
            return respond(summary());
          default:
            fail('Solicitud inesperada: ${request.method} ${request.url.path}');
        }
      }),
    );
    addTearDown(api.close);
    final auth = AuthRepository(api);
    await tester.runAsync(() => auth.signIn('test@example.test', 'demo'));
    await tester.pumpWidget(
      MaterialApp(
        home: ComplianceReviewPage(
          obligationId: 5,
          repository: ComplianceReviewRepository(api, auth),
          correctives: CorrectiveRepository(api, auth),
          caseActivity: CaseActivityRepository(api, auth),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Limpieza de recepción'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Gestionar correctivas').hitTestable(),
      120,
    );
    await tester.tap(find.text('Gestionar correctivas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asignar correctiva'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Responsable'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Operaria de prueba').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField),
      'Revisar el piso de recepción',
    );
    await tester.tap(find.text('Elegir fecha objetivo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asignar'));
    await tester.pumpAndSettle();
    expect(assignment['assigneeId'], 3);
    expect(assignment['description'], 'Revisar el piso de recepción');
    expect(assignment['targetDate'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    await tester.tap(find.text('Revisar el piso de recepción'));
    await tester.pumpAndSettle();
    expect(find.text('Limpieza corregida'), findsOneWidget);
    expect(find.text('Foto 1'), findsOneWidget);
    final verify = find.text('Verificar y cerrar');
    await tester.ensureVisible(verify);
    await tester.tap(verify);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Prueba revisada');
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(verification, {'expectedVersion': 1, 'reason': 'Prueba revisada'});
    expect(verify, findsNothing);
    expect(find.text('Cerrada'), findsWidgets);
  });
}
