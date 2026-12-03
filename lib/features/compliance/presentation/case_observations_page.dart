import 'package:flutter/material.dart';

import '../../../app/opervia_theme.dart';
import '../../../core/format/lima_time.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/async_state_view.dart';
import '../data/case_activity_repository.dart';

class CaseObservationsPage extends StatefulWidget {
  const CaseObservationsPage({
    super.key,
    required this.caseId,
    required this.caseTitle,
    required this.canEvaluate,
    required this.repository,
  });

  final int caseId;
  final String caseTitle;
  final bool canEvaluate;
  final CaseActivityRepository repository;

  @override
  State<CaseObservationsPage> createState() => _CaseObservationsPageState();
}

class _CaseObservationsPageState extends State<CaseObservationsPage> {
  late Future<List<CaseObservation>> _observations = widget.repository
      .observations(widget.caseId);

  void _reload() {
    setState(() {
      _observations = widget.repository.observations(widget.caseId);
    });
  }

  Future<void> _edit([CaseObservation? previous]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ObservationForm(
        caseId: widget.caseId,
        repository: widget.repository,
        previous: previous,
      ),
    );
    if (!mounted) return;
    if (saved == true) {
      final label = previous == null
          ? 'Observación registrada.'
          : 'Corrección registrada.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(label)));
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Observaciones del cliente'),
      actions: [
        IconButton(
          tooltip: 'Actualizar observaciones',
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: OperviaContent(
      child: SafeArea(
        top: false,
        child: FutureBuilder<List<CaseObservation>>(
          future: _observations,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              return ErrorView(
                message: error is ApiException
                    ? error.message
                    : 'No se pudieron cargar las observaciones.',
                onRetry: _reload,
              );
            }
            final observations = snapshot.requireData;
            final revisions = <String, int>{};
            for (final observation in observations) {
              revisions.update(
                observation.seriesId,
                (current) => current > observation.revision
                    ? current
                    : observation.revision,
                ifAbsent: () => observation.revision,
              );
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.caseTitle,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.add_comment_outlined),
                  label: const Text('Registrar observación'),
                ),
                const SizedBox(height: 16),
                if (observations.isEmpty)
                  const Text('Este caso todavía no tiene observaciones.'),
                for (final observation in observations)
                  _ObservationCard(
                    observation: observation,
                    onEdit:
                        revisions[observation.seriesId] == observation.revision
                        ? () => _edit(observation)
                        : null,
                    onEvaluate: widget.canEvaluate
                        ? () => Navigator.of(context).pop(observation)
                        : null,
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _ObservationCard extends StatelessWidget {
  const _ObservationCard({
    required this.observation,
    required this.onEdit,
    required this.onEvaluate,
  });

  final CaseObservation observation;
  final VoidCallback? onEdit;
  final VoidCallback? onEvaluate;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(
              '${observation.origin.label} · Revisión ${observation.revision}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(observation.description),
            Text('Observada el ${formatCalendarDay(observation.observedDate)}'),
            Text(
              'Registrada el ${formatLimaDateTime(observation.recordedAt)} (Lima)',
            ),
            if (observation.amendmentReason case final String reason)
              Text('Motivo de corrección · $reason'),
            if (onEdit != null || onEvaluate != null)
              Wrap(
                spacing: 8,
                children: [
                  if (onEdit != null)
                    TextButton(
                      onPressed: onEdit,
                      child: const Text('Corregir'),
                    ),
                  if (onEvaluate != null)
                    OutlinedButton(
                      onPressed: onEvaluate,
                      child: const Text('Reevaluar con observación'),
                    ),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}

class _ObservationForm extends StatefulWidget {
  const _ObservationForm({
    required this.caseId,
    required this.repository,
    required this.previous,
  });

  final int caseId;
  final CaseActivityRepository repository;
  final CaseObservation? previous;

  @override
  State<_ObservationForm> createState() => _ObservationFormState();
}

class _ObservationFormState extends State<_ObservationForm> {
  final _form = GlobalKey<FormState>();
  late final _description = TextEditingController(
    text: widget.previous?.description,
  );
  final _reason = TextEditingController();
  late ObservationOrigin? _origin = widget.previous?.origin;
  late DateTime? _date = widget.previous?.observedDate;
  String? _error;
  bool _saving = false;
  bool _stale = false;

  @override
  void dispose() {
    _description.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(limaWallTime(DateTime.now()));
    final date = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      currentDate: today,
      firstDate: DateTime(1900),
      lastDate: today,
      helpText: 'Fecha de la observación (Lima)',
      confirmText: 'Seleccionar',
      cancelText: 'Cancelar',
    );
    if (mounted && date != null) setState(() => _date = date);
  }

  Future<void> _save() async {
    if (_saving || _stale || !_form.currentState!.validate()) return;
    final date = _date;
    if (date == null) {
      setState(() => _error = 'Selecciona la fecha de la observación.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.recordObservation(
        widget.caseId,
        description: _description.text.trim(),
        origin: _origin!,
        date: date,
        previous: widget.previous,
        reason: _reason.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _stale = error.statusCode == 409;
        _error = _stale
            ? 'La observación cambió. Vuelve a la lista y actualízala.'
            : error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.previous != null;
    return AlertDialog(
      title: Text(editing ? 'Corregir observación' : 'Registrar observación'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            DropdownButtonFormField<ObservationOrigin>(
              initialValue: _origin,
              decoration: const InputDecoration(labelText: 'Origen'),
              isExpanded: true,
              items: [
                for (final origin in ObservationOrigin.values)
                  DropdownMenuItem(value: origin, child: Text(origin.label)),
              ],
              onChanged: _saving || _stale ? null : (value) => _origin = value,
              validator: (value) =>
                  value == null ? 'Selecciona el origen.' : null,
            ),
            OutlinedButton.icon(
              onPressed: _saving || _stale ? null : _pickDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(
                _date == null
                    ? 'Elegir fecha observada'
                    : formatCalendarDay(_date!),
              ),
            ),
            TextFormField(
              controller: _description,
              enabled: !_saving && !_stale,
              decoration: const InputDecoration(labelText: 'Descripción'),
              minLines: 2,
              maxLines: 5,
              maxLength: 4000,
              validator: _required,
            ),
            if (editing)
              TextFormField(
                controller: _reason,
                enabled: !_saving && !_stale,
                decoration: const InputDecoration(
                  labelText: 'Motivo de la corrección',
                ),
                maxLength: 1000,
                validator: _required,
              ),
            if (_error case final String message)
              Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving || _stale ? null : _save,
          child: Text(_saving ? 'Guardando…' : 'Guardar'),
        ),
      ],
    );
  }

  String? _required(String? value) =>
      (value ?? '').trim().isEmpty ? 'Completa este campo.' : null;
}
