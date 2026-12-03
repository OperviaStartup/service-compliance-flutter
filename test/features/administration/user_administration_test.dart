import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:service_compliance/app/app.dart';
import 'package:service_compliance/core/network/api_client.dart';

void main() {
  testWidgets('el administrador invita por sede y libera el último cupo', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final calls = <String>[];
    bool invited = false;
    bool suspended = false;
    http.Response respond(Object content, [int status = 200]) =>
        http.Response.bytes(utf8.encode(jsonEncode(content)), status);
    final api = ApiClient(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        final path = request.url.path;
        calls.add('${request.method} $path');
        if (path == '/api/v1/auth/login') {
          return respond({
            'token': 'admin-test',
            'refreshToken': 'refresh-test',
            'fullName': 'Admin de prueba',
            'email': 'admin@example.test',
            'role': 'ADMIN',
          });
        }
        expect(request.headers['authorization'], 'Bearer admin-test');
        switch ((request.method, path)) {
          case ('GET', '/api/v1/user-administration'):
            return respond({
              'administratorId': 1,
              'seats': {
                'subscribed': true,
                'activeSubscription': true,
                'limit': 3,
                'activeUsers': suspended ? 1 : 2,
                'pendingInvitations': invited ? 1 : 0,
                'available': 3 - (suspended ? 1 : 2) - (invited ? 1 : 0),
              },
              'sites': [
                {'id': 7, 'name': 'Sede Central'},
                {'id': 8, 'name': 'Anexo'},
              ],
              'users': [
                {
                  'id': 1,
                  'fullName': 'Admin de prueba',
                  'email': 'admin@example.test',
                  'role': 'ADMIN',
                  'siteId': 7,
                  'active': true,
                },
                {
                  'id': 2,
                  'fullName': 'Cuenta de prueba',
                  'email': 'user@example.test',
                  'role': 'SUPERVISOR',
                  'siteId': 7,
                  'active': !suspended,
                },
              ],
              'invitations': [
                if (invited)
                  {
                    'id': 'invite-1',
                    'fullName': 'Operario nuevo',
                    'email': 'operator@example.test',
                    'role': 'OPERATOR',
                    'siteId': 8,
                    'deliveryStatus': 'PENDING',
                    'expiresAt': '2026-12-04T10:15:00Z',
                  },
              ],
            });
          case ('POST', '/api/v1/invitations'):
            expect(jsonDecode(request.body), {
              'fullName': 'Operario nuevo',
              'email': 'operator@example.test',
              'documentNumber': '12345678',
              'role': 'OPERATOR',
              'siteId': 8,
            });
            invited = true;
            return respond({'deliveryStatus': 'PENDING'}, 201);
          case ('DELETE', '/api/v1/invitations/invite-1'):
            invited = false;
            return http.Response('', 204);
          case ('POST', '/api/v1/users/2/suspend'):
            suspended = true;
            return http.Response('', 204);
          default:
            fail('Petición inesperada: ${request.method} $path');
        }
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(OperviaApp(api: api));
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'admin@example.test',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'demo-password');
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
    expect(find.text('1 disponible de 3'), findsOneWidget);
    expect(find.byTooltip('Acciones de Admin de prueba'), findsNothing);

    await tester.tap(find.text('Invitar usuario'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Operario nuevo');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'operator@example.test',
    );
    await tester.enterText(find.byType(TextFormField).at(2), '12345678');
    await tester.tap(find.text('Rol'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Operario').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sede'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anexo').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar invitación'));
    await tester.pumpAndSettle();
    expect(
      find.text('No hay cupos disponibles para otra invitación.'),
      findsOneWidget,
    );
    final invite = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Invitar usuario'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(invite.onPressed, isNull);
    expect(find.text('Operario nuevo'), findsOneWidget);
    expect(find.text('2 cuentas activas · 1 reserva'), findsOneWidget);
    await tester.tap(
      find.byTooltip('Acciones de invitación de Operario nuevo'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar invitación'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cancelar invitación'));
    await tester.pumpAndSettle();
    expect(find.text('No hay invitaciones pendientes.'), findsOneWidget);
    expect(find.text('1 disponible de 3'), findsOneWidget);

    await tester.tap(find.text('Usuarios'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Acciones de Cuenta de prueba'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suspender cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suspender'));
    await tester.pumpAndSettle();
    expect(find.text('2 disponibles de 3'), findsOneWidget);
    expect(calls, contains('POST /api/v1/users/2/suspend'));
  });
}
