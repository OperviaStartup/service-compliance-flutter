import 'dart:typed_data';

import 'package:flutter/material.dart';

Future<void> showEvidencePhoto(
  BuildContext context,
  Future<Uint8List> photo, {
  required String description,
}) => showDialog<void>(
  context: context,
  builder: (_) => AlertDialog(
    title: const Text('Evidencia fotográfica'),
    content: FutureBuilder<Uint8List>(
      future: photo,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('No se pudo mostrar la fotografía.');
        }
        if (!snapshot.hasData) {
          return const Center(
            heightFactor: 2,
            child: CircularProgressIndicator(),
          );
        }
        return Image.memory(
          snapshot.requireData,
          semanticLabel: description,
          errorBuilder: (_, _, _) =>
              const Text('No se pudo mostrar la fotografía.'),
        );
      },
    ),
    actions: [
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ),
    ],
  ),
);
