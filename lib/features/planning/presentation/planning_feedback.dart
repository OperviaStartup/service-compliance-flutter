import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';

String planningError(Object? error) => switch (error) {
  ApiException(code: 'ACTIVATION_REQUIREMENTS_MISSING') =>
    'Agrega las definiciones requeridas para activar el plan.',
  ApiException(code: 'PLAN_PERIOD_OVERLAP') =>
    'Ya hay un plan activo para ese servicio, sede y periodo.',
  ApiException(code: 'AMENDMENT_ALREADY_EXISTS') =>
    'Ya existe una nueva versión en borrador. Ábrela desde la lista de planes.',
  ApiException(statusCode: 409) => 'La operación entró en conflicto con el estado actual. Revisa los datos actualizados.',
  ApiException(statusCode: 403) =>
    'Tu cuenta no tiene acceso a esta operación.',
  ApiException(statusCode: 404) =>
    'El registro o la opción ya no está disponible en este entorno.',
  ApiException(statusCode: 400) =>
    'La API rechazó los datos. Revisa fechas, campos y requisitos.',
  ApiException(:final message) => message,
  _ => 'Ocurrió un error al consultar los datos de planificación.',
};

void planningMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirmPlanning(
  BuildContext context,
  String title,
  String description,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
