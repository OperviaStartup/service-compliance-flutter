import 'package:flutter/material.dart';

import '../../../app/opervia_theme.dart';
import '../../../core/format/lima_time.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/async_state_view.dart';
import '../data/case_activity_repository.dart';

class CaseHistoryPage extends StatefulWidget {
  const CaseHistoryPage({
    super.key,
    required this.caseId,
    required this.caseTitle,
    required this.repository,
  });

  final int caseId;
  final String caseTitle;
  final CaseActivityRepository repository;

  @override
  State<CaseHistoryPage> createState() => _CaseHistoryPageState();
}

class _CaseHistoryPageState extends State<CaseHistoryPage> {
  final _events = <String, CaseEvent>{};
  String? _cursor;
  String? _error;
  bool _busy = false;
  bool _retryAppend = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool append = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.history(
        widget.caseId,
        cursor: append ? _cursor : null,
      );
      if (!mounted) return;
      setState(() {
        if (!append) _events.clear();
        for (final event in result.events) {
          _events[event.id] = event;
        }
        _cursor = result.nextCursor;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _retryAppend = append;
        _error = error.statusCode == 404
            ? 'El historial no está disponible para este caso.'
            : error.message;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Historial del caso'),
      actions: [
        IconButton(
          tooltip: 'Actualizar historial',
          onPressed: _busy ? null : _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: OperviaContent(
      child: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.caseTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            if (_events.isEmpty && !_busy && _error == null)
              const Text('Todavía no hay eventos en este caso.'),
            for (final event in _events.values) _CaseHistoryEntry(event),
            if (_busy)
              const Padding(padding: EdgeInsets.all(16), child: LoadingView())
            else if (_error case final String message)
              ErrorView(
                message: message,
                onRetry: () => _load(append: _retryAppend),
              )
            else if (_cursor != null)
              OutlinedButton(
                onPressed: () => _load(append: true),
                child: const Text('Cargar más eventos'),
              ),
          ],
        ),
      ),
    ),
  );
}

class _CaseHistoryEntry extends StatelessWidget {
  const _CaseHistoryEntry(this.event);

  final CaseEvent event;

  @override
  Widget build(BuildContext context) {
    final (icon, title, detail) = _presentation(event);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
          title: Text(title),
          subtitle: Text(
            [
              if (detail.isNotEmpty) detail,
              '${formatLimaDateTime(event.occurredAt)} (Lima)',
              if (event.actorKind == 'USER' && event.actorId != null)
                'Usuario ${event.actorId}'
              else
                'Autor sin registro',
            ].join('\n'),
          ),
        ),
      ),
    );
  }
}

(IconData, String, String) _presentation(CaseEvent event) {
  final data = event.attributes;
  final detail = switch (event.type) {
    'COMPLIANCE_RESULT_RECORDED' =>
      '${_outcome(data['outcome'])} · Versión ${data['decisionVersion']}',
    'CLIENT_OBSERVATION_RECORDED' || 'CLIENT_OBSERVATION_AMENDED' =>
      '${ObservationOrigin.parse(data['origin']?.toString() ?? '').label} · Revisión ${data['revision']}',
    'CORRECTIVE_ATTENTION_SUBMITTED' => 'Envío ${data['submissionNumber']}',
    'EVIDENCE_ATTACHED' => switch (data['evidenceType']) {
      'PHOTO' => 'Fotografía',
      'QR_CODE' => 'Código QR',
      'LOCATION' => 'Ubicación',
      'SIGNATURE' => 'Firma',
      _ => '',
    },
    _ => '',
  };
  final (icon, label) = switch (event.type) {
    'EXECUTION_STARTED' => (Icons.play_circle_outline, 'Ejecución iniciada'),
    'EXECUTION_SUBMITTED' => (Icons.send_outlined, 'Ejecución enviada'),
    'EXECUTION_RECORDED' => (Icons.assignment_outlined, 'Ejecución registrada'),
    'EVIDENCE_ATTACHED' => (Icons.photo_outlined, 'Evidencia adjunta'),
    'EXCEPTION_REPORTED' => (
      Icons.warning_amber_outlined,
      'Impedimento reportado',
    ),
    'COMPLIANCE_RESULT_RECORDED' => (
      Icons.fact_check_outlined,
      'Resultado registrado',
    ),
    'CLIENT_OBSERVATION_RECORDED' => (
      Icons.comment_outlined,
      'Observación registrada',
    ),
    'CLIENT_OBSERVATION_AMENDED' => (
      Icons.edit_outlined,
      'Observación corregida',
    ),
    'CORRECTIVE_ACTION_ASSIGNED' => (
      Icons.assignment_ind_outlined,
      'Correctiva asignada',
    ),
    'CORRECTIVE_ATTENTION_SUBMITTED' => (
      Icons.send_outlined,
      'Atención enviada',
    ),
    'CORRECTIVE_ACTION_RETURNED' => (Icons.reply, 'Atención devuelta'),
    'CORRECTIVE_ACTION_VERIFIED' => (Icons.task_alt, 'Correctiva cerrada'),
    _ => (Icons.history, 'Evento del caso'),
  };
  return (icon, label, detail);
}

String _outcome(Object? outcome) => switch (outcome) {
  'COMPLIANT' => 'Conforme',
  'NON_COMPLIANT' => 'No conforme',
  'EXCEPTION_ACCEPTED' => 'Excepción aceptada',
  _ => 'Resultado sin etiqueta',
};
