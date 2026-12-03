import 'package:flutter/material.dart';

import '../../../app/opervia_theme.dart';
import '../../../core/format/lima_time.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/async_state_view.dart';
import '../data/corrective_repository.dart';
import 'evidence_photo.dart';

class CorrectivesPage extends StatefulWidget {
  const CorrectivesPage({
    super.key,
    required this.caseId,
    required this.caseTitle,
    required this.repository,
  });

  final int caseId;
  final String caseTitle;
  final CorrectiveRepository repository;

  @override
  State<CorrectivesPage> createState() => _CorrectivesPageState();
}

class _CorrectivesPageState extends State<CorrectivesPage> {
  late Future<CaseCorrectives> _actions = widget.repository.forCase(
    widget.caseId,
  );

  void _reload() {
    setState(() {
      _actions = widget.repository.forCase(widget.caseId);
    });
  }

  Future<void> _assign(List<AssigneeOption> assignees) async {
    final assigned = await showDialog<bool>(
      context: context,
      builder: (_) => _AssignDialog(
        repository: widget.repository,
        caseId: widget.caseId,
        assignees: assignees,
      ),
    );
    if (!mounted) return;
    if (assigned == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Acción correctiva asignada.')),
      );
      _reload();
    }
  }

  Future<void> _open(CorrectiveSummary summary) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _CorrectiveActionPage(
          summary: summary,
          repository: widget.repository,
        ),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Acciones correctivas'),
      actions: [
        IconButton(
          onPressed: _reload,
          tooltip: 'Actualizar correctivas',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: OperviaContent(
      child: SafeArea(
        top: false,
        child: FutureBuilder<CaseCorrectives>(
          future: _actions,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              return ErrorView(
                message: _message(snapshot.error),
                onRetry: _reload,
              );
            }
            final result = snapshot.requireData;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.caseTitle,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                if (result.canAssign && result.assignees.isNotEmpty)
                  FilledButton.icon(
                    onPressed: () => _assign(result.assignees),
                    icon: const Icon(Icons.add),
                    label: const Text('Asignar correctiva'),
                  )
                else if (result.canAssign)
                  const Text(
                    'Tu sede no tiene operarios activos para asignar.',
                  ),
                const SizedBox(height: 16),
                if (result.actions.isEmpty)
                  const Text(
                    'Este caso todavía no tiene acciones correctivas.',
                  ),
                for (final action in result.actions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        title: Text(
                          action.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${_status(action.status)} · ${_assignee(action)}\n'
                          'Fecha objetivo · ${_date(action.targetDate)}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(action),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _CorrectiveActionPage extends StatefulWidget {
  const _CorrectiveActionPage({
    required this.summary,
    required this.repository,
  });

  final CorrectiveSummary summary;
  final CorrectiveRepository repository;

  @override
  State<_CorrectiveActionPage> createState() => _CorrectiveActionPageState();
}

class _CorrectiveActionPageState extends State<_CorrectiveActionPage> {
  late Future<CorrectiveDetail> _detail = widget.repository.detail(
    widget.summary.id,
  );

  void _reload() {
    setState(() {
      _detail = widget.repository.detail(widget.summary.id);
    });
  }

  Future<void> _decide(
    CorrectiveDetail action,
    CorrectiveDecision decision,
  ) async {
    final closed = decision == CorrectiveDecision.verify;
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _DecisionDialog(
        title: closed ? 'Verificar y cerrar' : 'Devolver al operario',
        onSubmit: (reason) =>
            widget.repository.decide(action, decision, reason),
      ),
    );
    if (!mounted) return;
    if (changed == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(closed ? 'Acción cerrada.' : 'Atención devuelta.'),
        ),
      );
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Detalle de atención'),
      actions: [
        IconButton(
          onPressed: _reload,
          tooltip: 'Actualizar atención',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: OperviaContent(
      child: SafeArea(
        top: false,
        child: FutureBuilder<CorrectiveDetail>(
          future: _detail,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              return ErrorView(
                message: _message(snapshot.error),
                onRetry: _reload,
              );
            }
            final action = snapshot.requireData;
            final summary = action.summary;
            final latestFirst = [...action.submissions]
              ..sort((left, right) => right.number.compareTo(left.number));
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  summary.description,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  _status(summary.status),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text('Responsable · ${_assignee(widget.summary)}'),
                Text('Fecha objetivo · ${_date(summary.targetDate)} (Lima)'),
                const SizedBox(height: 20),
                Text(
                  'Envíos del operario',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                if (latestFirst.isEmpty)
                  const Text('No hay envíos de atención.'),
                for (final submission in latestFirst)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Envío ${submission.number} · ${_time(submission.submittedAt)}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(submission.details),
                            if (submission.evidenceIds.isNotEmpty)
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final (index, id)
                                      in submission.evidenceIds.indexed)
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.photo_outlined),
                                      label: Text('Foto ${index + 1}'),
                                      onPressed: () => showEvidencePhoto(
                                        context,
                                        widget.repository.photo(summary.id, id),
                                        description: 'Fotografía de la atención correctiva',
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (action.state == 'ATTENTION_SUBMITTED') ...[
                  FilledButton(
                    onPressed: () => _decide(action, CorrectiveDecision.verify),
                    child: const Text('Verificar y cerrar'),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        _decide(action, CorrectiveDecision.returnAttention),
                    child: const Text('Devolver al operario'),
                  ),
                ],
                const SizedBox(height: 20),
                Text(
                  'Historial de la acción',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final event in action.events)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule),
                    title: Text(_status(event.state)),
                    subtitle: Text(
                      [_time(event.occurredAt), ?event.reason].join('\n'),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _AssignDialog extends StatefulWidget {
  const _AssignDialog({
    required this.repository,
    required this.caseId,
    required this.assignees,
  });

  final CorrectiveRepository repository;
  final int caseId;
  final List<AssigneeOption> assignees;

  @override
  State<_AssignDialog> createState() => _AssignDialogState();
}

class _AssignDialogState extends State<_AssignDialog> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  int? _assignee;
  DateTime? _targetDate;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(limaWallTime(DateTime.now()));
    final date = await showDatePicker(
      context: context,
      initialDate: _targetDate ?? today,
      currentDate: today,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year + 10, 12, 31),
      helpText: 'Fecha objetivo (Lima)',
    );
    if (mounted && date != null) setState(() => _targetDate = date);
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final date = _targetDate;
    if (date == null) {
      setState(() => _error = 'Selecciona la fecha objetivo.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.assign(
        widget.caseId,
        assigneeId: _assignee!,
        description: _description.text.trim(),
        targetDate: date.toIso8601String().substring(0, 10),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _message(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Asignar correctiva'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<int>(
            decoration: const InputDecoration(labelText: 'Responsable'),
            isExpanded: true,
            items: [
              for (final assignee in widget.assignees)
                DropdownMenuItem(
                  value: assignee.id,
                  child: Text(assignee.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            validator: (id) => id == null ? 'Selecciona un operario.' : null,
            onChanged: _saving ? null : (id) => _assignee = id,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _description,
            decoration: const InputDecoration(labelText: 'Acción requerida'),
            enabled: !_saving,
            minLines: 2,
            maxLines: 5,
            maxLength: 4000,
            validator: _requiredText,
          ),
          OutlinedButton.icon(
            onPressed: _saving ? null : _pickDate,
            icon: const Icon(Icons.event_outlined),
            label: Text(
              _targetDate == null
                  ? 'Elegir fecha objetivo'
                  : formatCalendarDay(_targetDate!),
            ),
          ),
          if (_error case final String message) _FormError(message),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(_saving ? 'Asignando…' : 'Asignar'),
      ),
    ],
  );
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.title, required this.onSubmit});

  final String title;
  final Future<void> Function(String) onSubmit;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  bool _saving = false;
  bool _stale = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _stale || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_reason.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _stale = error is ApiException && error.statusCode == 409;
        _error = _message(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _reason,
            decoration: const InputDecoration(labelText: 'Motivo'),
            enabled: !_saving && !_stale,
            minLines: 2,
            maxLines: 5,
            maxLength: 2000,
            validator: _requiredText,
          ),
          if (_error case final String message) _FormError(message),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(),
        child: Text(_stale ? 'Volver al detalle' : 'Cancelar'),
      ),
      FilledButton(
        onPressed: _saving || _stale ? null : _save,
        child: Text(_saving ? 'Guardando…' : 'Confirmar'),
      ),
    ],
  );
}

class _FormError extends StatelessWidget {
  const _FormError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );
}

String? _requiredText(String? value) =>
    (value ?? '').trim().isEmpty ? 'Completa este campo.' : null;

String _assignee(CorrectiveSummary action) =>
    action.assigneeName ?? 'Operario ${action.assigneeId}';

String _date(String value) => switch (DateTime.tryParse(value)) {
  final DateTime date => formatCalendarDay(date),
  null => value,
};

String _time(String value) => switch (DateTime.tryParse(value)) {
  final DateTime date => '${formatLimaDateTime(date)} (Lima)',
  null => value,
};

String _status(String status) => switch (status) {
  'ASSIGNED' => 'Asignada',
  'ATTENTION_SUBMITTED' => 'Por verificar',
  'RETURNED' => 'Devuelta',
  'CLOSED' => 'Cerrada',
  'OVERDUE' => 'Vencida',
  _ => status,
};

String _message(Object? error) => switch (error) {
  ApiException(statusCode: 409) =>
    'El estado cambió. Vuelve a cargar los datos del caso.',
  ApiException(statusCode: 403) =>
    'Tu cuenta no tiene permiso para esta operación.',
  ApiException(statusCode: 404) =>
    'La correctiva no está disponible en esta sede o versión de la API.',
  ApiException(:final message) => message,
  _ => 'No se pudieron cargar las acciones correctivas.',
};
