import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:service_compliance/app/opervia_theme.dart';
import 'package:service_compliance/core/network/api_client.dart';
import 'package:service_compliance/features/authentication/data/auth_repository.dart';
import 'package:service_compliance/features/obligations/data/operational_repository.dart';
import 'package:service_compliance/features/obligations/presentation/operational_page.dart';
import 'package:service_compliance/features/obligations/presentation/widgets/obligation_card.dart';

const _sampleItems = [
  {
    'obligationId': 101,
    'activity': 'Limpieza de recepción',
    'siteName': 'Sede de prueba',
    'operatorName': 'Operario de prueba',
    'dueAt': '2026-12-03T03:30:00Z',
    'status': 'SUBMITTED',
    'reviewReady': true,
  },
  {
    'obligationId': 102,
    'activity': 'Limpieza de almacén',
    'siteName': 'Sede de prueba',
    'operatorName': null,
    'dueAt': '2026-12-03T15:30:00Z',
    'status': 'EXCEPTED',
    'reviewReady': false,
  },
];

Future<void> _showPage(
  WidgetTester tester,
  OperationalSection section,
  ValueChanged<int> onReview,
) async {
  final api = ApiClient(
    baseUrl: 'https://opervia.example.test',
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return http.Response(
          jsonEncode({
            'token': 'test-access',
            'refreshToken': 'test-refresh',
            'fullName': 'Supervisor de prueba',
            'email': 'supervisor@example.test',
            'role': 'SUPERVISOR',
          }),
          200,
        );
      }
      expect(request.url.path, '/api/v1/operational-obligations');
      expect(request.headers['authorization'], 'Bearer test-access');
      final statuses = request.url.queryParameters['status']?.split(',');
      if (section == OperationalSection.cases) {
        expect(statuses, unorderedEquals(['SUBMITTED', 'EXCEPTED']));
      } else {
        expect(statuses, isNull);
      }
      return http.Response(
        jsonEncode({
          'items': _sampleItems,
          'counts': {'SUBMITTED': 1, 'EXCEPTED': 1},
          'total': 2,
          'nextCursor': null,
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  );
  addTearDown(api.close);
  final auth = AuthRepository(api);
  await auth.signIn('supervisor@example.test', 'datos-de-prueba');
  await tester.pumpWidget(
    MaterialApp(
      theme: operviaTheme(compact: true),
      home: Scaffold(
        appBar: AppBar(title: const Text('Opervia · Datos de prueba')),
        body: OperationalPage(
          section: section,
          repository: OperationalRepository(api, auth),
          onReview: onReview,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final section in [
    OperationalSection.activities,
    OperationalSection.cases,
  ]) {
    testWidgets(
      '${section.title} carga tarjetas y abre solo la revisión disponible',
      (tester) async {
        final opened = <int>[];
        await _showPage(tester, section, opened.add);

        expect(find.byType(ObligationCard), findsNWidgets(2));
        expect(find.text('Obligación #101'), findsOneWidget);
        expect(find.text('Limpieza de recepción'), findsOneWidget);
        expect(find.text('Sede: Sede de prueba'), findsNWidgets(2));
        expect(find.text('Responsable: Operario de prueba'), findsOneWidget);
        expect(find.textContaining('Responsable:'), findsOneWidget);
        expect(find.text('Vence: 02/12/2026 22:30 (Lima)'), findsOneWidget);
        expect(find.text('Enviada'), findsOneWidget);
        expect(find.text('Con excepción'), findsOneWidget);
        expect(find.text('Pendiente de envío'), findsOneWidget);
        expect(find.text('Revisar evidencia'), findsOneWidget);

        await tester.tap(find.text('Limpieza de almacén'));
        expect(opened, isEmpty);
        await tester.tap(find.text('Revisar evidencia'));
        expect(opened, [101]);
      },
    );
  }

  testWidgets('una excepción enviada permite revisión en pantalla estrecha', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final opened = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            children: [
              ObligationCard(
                obligation: OperationalObligation.fromJson({
                  ..._sampleItems.last,
                  'activity': 'Limpieza de todas las áreas de almacenamiento',
                  'reviewReady': true,
                }),
                onReview: opened.add,
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Con excepción'), findsOneWidget);
    expect(find.text('Pendiente de envío'), findsNothing);
    await tester.ensureVisible(find.text('Revisar evidencia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisar evidencia'));
    expect(opened, [102]);
  });
}
