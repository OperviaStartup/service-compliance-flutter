import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/opervia_theme.dart';
import '../../../core/format/lima_time.dart';
import '../../../core/widgets/async_state_view.dart';
import '../data/planning_repository.dart';
import 'definition_editor.dart';
import 'planning_feedback.dart';

class PlanningPage extends StatefulWidget {
  const PlanningPage({super.key, required this.repository});
  final PlanningRepository repository;

  @override
  State<PlanningPage> createState() => _PlanningPageState();
}

class _PlanningPageState extends State<PlanningPage> {
  late Future<PlanningOverview> _overview = widget.repository.overview();

  void _reload() => setState(() => _overview = widget.repository.overview());

  Future<void> _openPlan(int id, PlanningOverview options) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            _PlanPage(id: id, repository: widget.repository, options: options),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _create(PlanningOverview options) async {
    final id = await showDialog<int>(
      context: context,
      builder: (_) =>
          _DraftDialog(repository: widget.repository, options: options),
    );
    if (mounted && id != null) await _openPlan(id, options);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Planes de servicio'),
      actions: [
        IconButton(
          tooltip: 'Actualizar planes',
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: OperviaContent(
      child: SafeArea(
        top: false,
        child: FutureBuilder<PlanningOverview>(
          future: _overview,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              return ErrorView(
                message: planningError(snapshot.error),
                onRetry: _reload,
              );
            }
            final data = snapshot.requireData;
            final canCreate = data.services.isNotEmpty && data.sites.isNotEmpty;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FilledButton.icon(
                  onPressed: canCreate ? () => _create(data) : null,
                  icon: const Icon(Icons.add),
                  label: const Text('Nuevo borrador'),
                ),
                if (!canCreate)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'La empresa necesita un servicio activo y una sede.',
                    ),
                  ),
                if (data.plans.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Todavía no hay planes de servicio.'),
                  ),
                for (final plan in data.plans)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.event_note_outlined),
                      title: Text(
                        _optionName(data.services, plan.serviceId, 'Servicio'),
                      ),
                      subtitle: Text(
                        '${_optionName(data.sites, plan.siteId, 'Sede')} · ${_state(plan.state)} v${plan.businessVersion}\n'
                        '${formatCalendarDay(plan.start)} al ${formatCalendarDay(plan.end)}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openPlan(plan.id, data),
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

String _optionName(List<NamedOption> options, int id, String label) =>
    options.where((option) => option.id == id).firstOrNull?.name ??
    '$label #$id';

String _state(String value) => switch (value) {
  'DRAFT' => 'Borrador',
  'ACTIVE' => 'Activo',
  'SUPERSEDED' => 'Reemplazado',
  _ => value,
};

class _DraftDialog extends StatefulWidget {
  const _DraftDialog({required this.repository, required this.options});
  final PlanningRepository repository;
  final PlanningOverview options;

  @override
  State<_DraftDialog> createState() => _DraftDialogState();
}

class _DraftDialogState extends State<_DraftDialog> {
  final _form = GlobalKey<FormState>();
  int? _siteId;
  int? _serviceId;
  DateTimeRange? _range;
  (int, int, DateTime, DateTime)? _lastRequest;
  String? _key;
  String? _error;
  bool _busy = false;

  Future<void> _pickPeriod() async {
    final now = limaWallTime(DateTime.now());
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5, 12, 31),
      initialDateRange: _range,
      helpText: 'Vigencia del plan en Lima',
      saveText: 'Aplicar',
    );
    if (mounted && range != null) setState(() => _range = range);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final range = _range;
    if (range == null) {
      setState(() => _error = 'Selecciona el periodo de vigencia.');
      return;
    }
    final request = (_serviceId!, _siteId!, range.start, range.end);
    if (request != _lastRequest) {
      final random = Random.secure();
      _key = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      _lastRequest = request;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final id = await widget.repository.createDraft(
        serviceId: request.$1,
        siteId: request.$2,
        start: request.$3,
        end: request.$4,
        idempotencyKey: _key!,
      );
      if (mounted) Navigator.pop(context, id);
    } catch (error) {
      if (mounted) setState(() => _error = planningError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Nuevo borrador'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<int>(
              decoration: const InputDecoration(labelText: 'Servicio'),
              isExpanded: true,
              items: [
                for (final option in widget.options.services)
                  DropdownMenuItem(value: option.id, child: Text(option.name)),
              ],
              onChanged: _busy ? null : (id) => _serviceId = id,
              validator: (id) => id == null ? 'Selecciona un servicio.' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              decoration: const InputDecoration(labelText: 'Sede'),
              isExpanded: true,
              items: [
                for (final option in widget.options.sites)
                  DropdownMenuItem(value: option.id, child: Text(option.name)),
              ],
              onChanged: _busy ? null : (id) => _siteId = id,
              validator: (id) => id == null ? 'Selecciona una sede.' : null,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickPeriod,
              icon: const Icon(Icons.date_range_outlined),
              label: Text(
                _range == null
                    ? 'Elegir vigencia'
                    : '${formatCalendarDay(_range!.start)} al ${formatCalendarDay(_range!.end)}',
              ),
            ),
            if (_error case final message?)
              Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Guardando…' : 'Crear borrador'),
        ),
      ],
    ),
  );
}

class _PlanPage extends StatefulWidget {
  const _PlanPage({
    required this.id,
    required this.repository,
    required this.options,
  });

  final int id;
  final PlanningRepository repository;
  final PlanningOverview options;

  @override
  State<_PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<_PlanPage> {
  late int _id = widget.id;
  late Future<PlanDetail> _detail = widget.repository.detail(_id);
  bool _busy = false;

  void _reload() => setState(() => _detail = widget.repository.detail(_id));

  Future<void> _run(Future<String> Function() action) async {
    setState(() => _busy = true);
    try {
      final message = await action();
      if (mounted) planningMessage(context, message);
    } catch (error) {
      if (mounted) planningMessage(context, planningError(error));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _detail = widget.repository.detail(_id);
        });
      }
    }
  }

  Future<void> _activate(PlanDetail detail) async {
    final confirmed = await confirmPlanning(
      context,
      'Activar plan',
      'Esta versión quedará activa. Los cambios posteriores se preparan en una nueva versión.',
      'Activar',
    );
    if (!confirmed || !mounted) return;
    await _run(() async {
      await widget.repository.activate(detail);
      return 'Plan activado.';
    });
  }

  Future<void> _amend(PlanDetail detail) => _run(() async {
    _id = await widget.repository.amend(detail);
    return 'Nueva versión en borrador.';
  });

  Future<void> _generate(PlanDetail detail) async {
    final plan = detail.plan;
    final dates = await showDateRangePicker(
      context: context,
      firstDate: plan.start,
      lastDate: plan.end,
      helpText: 'Periodo para generar en Lima',
      saveText: 'Generar',
    );
    if (!mounted || dates == null) return;
    await _run(() async {
      final count = await widget.repository.generate(
        plan.id,
        dates.start,
        dates.end,
      );
      return count == 1
          ? 'Se generó 1 obligación.'
          : 'Se generaron $count obligaciones.';
    });
  }

  Future<void> _edit(
    PlanDetail detail, [
    ObligationDefinition? definition,
  ]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DefinitionEditor(
          repository: widget.repository,
          plan: detail.plan,
          definition: definition,
        ),
      ),
    );
    if (!mounted || saved != true) return;
    planningMessage(context, 'Definición guardada.');
    _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Detalle del plan'),
      actions: [
        IconButton(
          tooltip: 'Actualizar plan',
          onPressed: _busy ? null : _reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: OperviaContent(
      child: SafeArea(
        top: false,
        child: FutureBuilder<PlanDetail>(
          future: _detail,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              return ErrorView(
                message: planningError(snapshot.error),
                onRetry: _reload,
              );
            }
            final detail = snapshot.requireData;
            final plan = detail.plan;
            final draft = plan.state == 'DRAFT';
            final active = plan.state == 'ACTIVE';
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    title: Text(
                      _optionName(
                        widget.options.services,
                        plan.serviceId,
                        'Servicio',
                      ),
                    ),
                    subtitle: Text(
                      [
                        _optionName(widget.options.sites, plan.siteId, 'Sede'),
                        '${_state(plan.state)} · Versión ${plan.businessVersion}',
                        '${formatCalendarDay(plan.start)} al ${formatCalendarDay(plan.end)}',
                        if (detail.activatedAt case final value?)
                          'Activado el ${formatLimaDateTime(value)}',
                        if (detail.supersedesId case final previous?)
                          'Reemplaza al plan #$previous',
                      ].join('\n'),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Definiciones',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (detail.definitions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Agrega al menos una definición para activar el plan.',
                    ),
                  ),
                for (final definition in detail.definitions)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.assignment_outlined),
                      title: Text(definition.activity),
                      subtitle: Text(
                        '${recurrenceLabel(definition.recurrence)} · ${definition.startTime}\n'
                        '${definition.acceptanceCriteria}',
                      ),
                      trailing: draft ? const Icon(Icons.edit_outlined) : null,
                      onTap: draft && !_busy
                          ? () => _edit(detail, definition)
                          : null,
                    ),
                  ),
                const SizedBox(height: 12),
                if (_busy) const LinearProgressIndicator(),
                if (draft) ...[
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _edit(detail),
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar definición'),
                  ),
                  FilledButton(
                    onPressed: _busy || detail.definitions.isEmpty
                        ? null
                        : () => _activate(detail),
                    child: const Text('Activar plan'),
                  ),
                ],
                if (active) ...[
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _generate(detail),
                    icon: const Icon(Icons.playlist_add_outlined),
                    label: const Text('Generar obligaciones'),
                  ),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _amend(detail),
                    child: const Text('Preparar nueva versión'),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );
}
