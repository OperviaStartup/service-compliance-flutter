import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/opervia_theme.dart';
import '../../../core/network/api_client.dart';

final _termsUrl = Uri.parse(
  'https://operviastartup.github.io/service-compliance-landingpage/terminos.html',
);
final _invitationCode = RegExp(r'^[A-Za-z0-9_-]{43}$');

class InvitationActivationPage extends StatefulWidget {
  const InvitationActivationPage({super.key, required this.activate});

  final Future<void> Function(String token, String password) activate;

  @override
  State<InvitationActivationPage> createState() =>
      _InvitationActivationPageState();
}

class _InvitationActivationPageState extends State<InvitationActivationPage> {
  final _form = GlobalKey<FormState>();
  final _invitation = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _termsRead = false;
  bool _busy = false;
  bool _activated = false;
  String? _error;

  @override
  void dispose() {
    _invitation.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _openTerms() async {
    try {
      if (await launchUrl(_termsUrl, mode: LaunchMode.externalApplication)) {
        return;
      }
    } on Exception {
      // Browser availability differs between platforms.
    }
    if (mounted) {
      setState(
        () => _error = 'No se pudieron abrir los términos. Consúltalos en el pie de página de Opervia.',
      );
    }
  }

  Future<void> _submit() async {
    if (_busy || !_termsRead || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final token = _extractCode(_invitation.text);
    if (token == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.activate(token, _password.text);
      if (!mounted) return;
      _invitation.clear();
      _password.clear();
      _confirmation.clear();
      setState(() => _activated = true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error.statusCode) {
          409 => 'La invitación ya no está disponible. Solicita una nueva al administrador.',
          400 => 'Revisa el código y los requisitos de la contraseña.',
          _ => error.message,
        };
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Activación de cuenta')),
      body: OperviaContent(
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                _activated ? 'Cuenta activa' : 'Activa tu cuenta',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              if (_activated) ...[
                const Text(
                  'Ya puedes iniciar sesión con tu correo o documento y la contraseña de tu cuenta.',
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Volver al inicio de sesión'),
                ),
              ] else ...[
                const Text(
                  'Pega el enlace o el código de la invitación que te entregó el administrador.',
                ),
                const SizedBox(height: 16),
                Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _invitation,
                        enabled: !_busy,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Enlace o código de invitación',
                        ),
                        validator: (value) => _extractCode(value ?? '') == null
                            ? 'Revisa el enlace o código.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: true,
                        autofillHints: const [AutofillHints.newPassword],
                        decoration: const InputDecoration(
                          labelText: 'Nueva contraseña',
                          helperText: 'Al menos 12 caracteres',
                        ),
                        validator: (value) {
                          final text = value ?? '';
                          return text.trim().isEmpty ||
                                  text.length < 12 ||
                                  utf8.encode(text).length > 72
                              ? 'Usa al menos 12 caracteres y hasta 72 bytes.'
                              : null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirmation,
                        enabled: !_busy,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Repite la contraseña',
                        ),
                        validator: (value) => value == _password.text
                            ? null
                            : 'Las contraseñas no coinciden.',
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _openTerms,
                  child: const Text('Términos y condiciones'),
                ),
                CheckboxListTile(
                  value: _termsRead,
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _termsRead = value ?? false),
                  title: const Text('He leído los términos del piloto'),
                ),
                if (_error case final error?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _termsRead && !_busy ? _submit : null,
                  child: Text(_busy ? 'Activando…' : 'Activar cuenta'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String? _extractCode(String input) {
  final value = input.trim();
  if (_invitationCode.hasMatch(value)) return value;
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'opervia' ||
      uri.authority != 'invitations' ||
      uri.path != '/accept') {
    return null;
  }
  final tokens = uri.queryParametersAll['token'];
  return tokens != null &&
          tokens.length == 1 &&
          _invitationCode.hasMatch(tokens.single)
      ? tokens.single
      : null;
}
