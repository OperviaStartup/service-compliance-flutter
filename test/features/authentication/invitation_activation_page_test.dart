import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:service_compliance/features/authentication/presentation/invitation_activation_page.dart';

void main() {
  testWidgets('requires reviewing terms before submitting the invitation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final token = List.filled(43, 'A').join();
    const password = 'DemoOnlyPass2026';
    final submitted = <(String, String)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: InvitationActivationPage(
          activate: (code, value) async => submitted.add((code, value)),
        ),
      ),
    );

    final fields = find.byType(TextFormField);
    await tester.enterText(
      fields.at(0),
      'opervia://invitations/accept?token=$token',
    );
    await tester.enterText(fields.at(1), password);
    await tester.enterText(fields.at(2), password);
    final button = find.widgetWithText(FilledButton, 'Activar cuenta');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(find.text('Términos y condiciones'), findsOneWidget);
    expect(submitted, isEmpty);

    await tester.tap(find.text('He leído los términos del piloto'));
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(submitted, [(token, password)]);
    expect(find.text('Cuenta activa'), findsOneWidget);
  });
}
