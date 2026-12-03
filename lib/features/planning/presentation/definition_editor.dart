import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/opervia_theme.dart';
import '../../../core/format/lima_time.dart';
import '../data/planning_repository.dart';
import 'planning_feedback.dart';

const _recurrences = {
  'ONCE': 'Una vez',
  'DAILY': 'Diaria',
  'WEEKLY': 'Semanal',
};
const _days = {
  'MONDAY': 'Lun',
  'TUESDAY': 'Mar',
  'WEDNESDAY': 'Mié',
  'THURSDAY': 'Jue',
  'FRIDAY': 'Vie',
  'SATURDAY': 'Sáb',
  'SUNDAY': 'Dom',
};
const _evidenceTypes = {
  'PHOTO': 'Fotografía',
  'QR_CODE': 'Código QR',
  'LOCATION': 'Ubicación',
  'SIGNATURE': 'Firma',
};

String recurrenceLabel(String value) => _recurrences[value] ?? value;

class DefinitionEditor extends StatefulWidget {
  const DefinitionEditor({
    super.key,
    required this.repository,
    required this.plan,
    this.definition,
  });
  final PlanningRepository repository;
  final PlanSummary plan;
  final ObligationDefinition? definition;

  @override
  State<DefinitionEditor> createState() => _DefinitionEditorState();
}

class _DefinitionEditorState extends State<DefinitionEditor> {
  final _form = GlobalKey<FormState>();
  late final _activity = TextEditingController(
    text: widget.definition?.activity,
  );
  late final _instructions = TextEditingController(
    text: widget.definition?.instructions,
  );
  late final _criteria = TextEditingController(
    text: widget.definition?.acceptanceCriteria,
  );
  late final _duration = TextEditingController(
    text: '${widget.definition?.duration ?? 30}',
  );
  late final _interval = TextEditingController(
    text: '${widget.definition?.interval ?? 1}',
  );
  late String _recurrence = widget.definition?.recurrence ?? 'ONCE';
  late DateTime _occurrence =
      widget.definition?.occurrence ?? widget.plan.start;
  late TimeOfDay _start = _initialTime();
  late final _selectedDays = {...?widget.definition?.days};
  late final _evidence = {
    for (final rule in widget.definition?.evidence ?? const <EvidenceRule>[])
      rule.type: rule,
  };
  bool _busy = false;
  String? _error;

  TimeOfDay _initialTime() {
    final parts = widget.definition?.startTime.split(':');
    if (parts == null || parts.length < 2) {
      return const TimeOfDay(hour: 9, minute: 0);
    }
    return TimeOfDay(hour: int.parse(parts.first), minute: int.parse(parts[1]));
  }

  @override
  void dispose() {
    for (final controller in [
      _activity,
      _instructions,
      _criteria,
      _duration,
      _interval,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickOccurrence() async {
    final date = await showDatePicker(
      context: context,
      firstDate: widget.plan.start,
      lastDate: widget.plan.end,
      initialDate: _occurrence,
      helpText: 'Fecha de ejecución',
    );
    if (mounted && date != null) setState(() => _occurrence = date);
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(context: context, initialTime: _start);
    if (mounted && time != null) setState(() => _start = time);
  }

  Future<void> _configureEvidence(String type) async {
    final rule = await showDialog<EvidenceRule>(
      context: context,
      builder: (_) => _EvidenceDialog(type: type, initial: _evidence[type]),
    );
    if (mounted && rule != null) setState(() => _evidence[type] = rule);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_recurrence == 'WEEKLY' && _selectedDays.isEmpty) {
      setState(() => _error = 'Selecciona al menos un día de la semana.');
      return;
    }
    if (_evidence.isEmpty) {
      setState(() => _error = 'Configura al menos una regla de evidencia.');
      return;
    }
    final original = widget.definition;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.saveDefinition(widget.plan.id, widget.plan.siteId, (
        id: original?.id ?? 0,
        version: original?.version ?? 0,
        activity: _activity.text.trim(),
        instructions: _instructions.text.trim(),
        acceptanceCriteria: _criteria.text.trim(),
        recurrence: _recurrence,
        occurrence: _recurrence == 'ONCE' ? _occurrence : null,
        interval: _recurrence == 'ONCE' ? 1 : int.parse(_interval.text),
        days: _recurrence == 'WEEKLY' ? _selectedDays : <String>{},
        startTime:
            '${_start.hour.toString().padLeft(2, '0')}:${_start.minute.toString().padLeft(2, '0')}',
        duration: int.parse(_duration.text),
        evidence: _evidence.values.toList(),
      ), creating: original == null);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = planningError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  TextFormField _text(
    TextEditingController controller,
    String label,
    int length, {
    int lines = 1,
  }) => TextFormField(
    controller: controller,
    enabled: !_busy,
    maxLength: length,
    maxLines: lines,
    decoration: InputDecoration(labelText: label),
    validator: (value) =>
        value == null || value.trim().isEmpty ? 'Completa este campo.' : null,
  );

  TextFormField _number(
    TextEditingController controller,
    String label,
    int max,
  ) => TextFormField(
    controller: controller,
    enabled: !_busy,
    decoration: InputDecoration(labelText: label),
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    validator: (value) {
      final number = int.tryParse(value ?? '');
      return number == null || number < 1 || number > max
          ? 'Escribe un número del 1 al $max.'
          : null;
    },
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.definition == null ? 'Nueva definición' : 'Editar definición',
        ),
      ),
      body: OperviaContent(
        child: SafeArea(
          top: false,
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _text(_activity, 'Actividad', 255),
                _text(_instructions, 'Instrucciones', 2000, lines: 2),
                _text(_criteria, 'Criterio de aceptación', 2000, lines: 2),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: 'Frecuencia'),
                  initialValue: _recurrence,
                  items: [
                    for (final entry in _recurrences.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() => _recurrence = value);
                          }
                        },
                ),
                const SizedBox(height: 12),
                if (_recurrence == 'ONCE')
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    onPressed: _busy ? null : _pickOccurrence,
                    label: Text(formatCalendarDay(_occurrence)),
                  )
                else
                  _number(
                    _interval,
                    _recurrence == 'DAILY'
                        ? 'Cada cuántos días'
                        : 'Cada cuántas semanas',
                    30,
                  ),
                if (_recurrence == 'WEEKLY')
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final day in _days.entries)
                        FilterChip(
                          label: Text(day.value),
                          selected: _selectedDays.contains(day.key),
                          onSelected: _busy
                              ? null
                              : (selected) => setState(() {
                                  if (selected) {
                                    _selectedDays.add(day.key);
                                  } else {
                                    _selectedDays.remove(day.key);
                                  }
                                }),
                        ),
                    ],
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickTime,
                  icon: const Icon(Icons.schedule),
                  label: Text('Inicio en Lima · ${_start.format(context)}'),
                ),
                const SizedBox(height: 12),
                _number(_duration, 'Duración en minutos', 1440),
                const SizedBox(height: 20),
                Text(
                  'Reglas de evidencia',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final type in _evidenceTypes.entries)
                  Card(
                    child: ListTile(
                      onTap: _busy ? null : () => _configureEvidence(type.key),
                      title: Text(type.value),
                      subtitle: Text(switch (_evidence[type.key]) {
                        final rule? =>
                          '${rule.required ? 'Obligatoria' : 'Opcional'} · ${rule.minimum} a ${rule.maximum}',
                        null => 'Sin definir',
                      }),
                      trailing: _evidence.containsKey(type.key)
                          ? IconButton(
                              tooltip: 'Quitar ${type.value.toLowerCase()}',
                              onPressed: _busy
                                  ? null
                                  : () => setState(
                                      () => _evidence.remove(type.key),
                                    ),
                              icon: const Icon(Icons.remove_circle_outline),
                            )
                          : const Icon(Icons.add),
                    ),
                  ),
                if (_error case final error?)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: Text(_busy ? 'Guardando…' : 'Guardar definición'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _EvidenceDialog extends StatefulWidget {
  const _EvidenceDialog({required this.type, this.initial});
  final String type;
  final EvidenceRule? initial;

  @override
  State<_EvidenceDialog> createState() => _EvidenceDialogState();
}

class _EvidenceDialogState extends State<_EvidenceDialog> {
  final _form = GlobalKey<FormState>();
  late bool _required = widget.initial?.required ?? true;
  late bool _requireLocation =
      widget.initial?.constraints['requireGeolocation'] == 'true';
  late final _minimum = TextEditingController(
    text: '${widget.initial?.minimum ?? 1}',
  );
  late final _maximum = TextEditingController(
    text: '${widget.initial?.maximum ?? 1}',
  );
  late final _constraint = TextEditingController(
    text: widget.initial?.constraints[_constraintKey],
  );

  String get _constraintKey => switch (widget.type) {
    'PHOTO' => 'maxAgeMinutes',
    'QR_CODE' => 'expectedPrefix',
    'LOCATION' => 'maxAccuracyMeters',
    _ => 'signerLabel',
  };

  String get _constraintLabel => switch (widget.type) {
    'PHOTO' => 'Antigüedad máxima en minutos',
    'QR_CODE' => 'Prefijo del código',
    'LOCATION' => 'Precisión máxima en metros',
    _ => 'Nombre o cargo del firmante',
  };

  @override
  void dispose() {
    _minimum.dispose();
    _maximum.dispose();
    _constraint.dispose();
    super.dispose();
  }

  String? _validateConstraint(String? text) {
    final value = text?.trim() ?? '';
    if (value.isEmpty) return null;
    if (widget.type == 'PHOTO') {
      final minutes = int.tryParse(value);
      if (minutes == null || minutes < 1 || minutes > 1440) {
        return 'Usa entre 1 y 1440 minutos.';
      }
    }
    if (widget.type == 'LOCATION') {
      final meters = double.tryParse(value);
      if (meters == null || !meters.isFinite || meters < 1 || meters > 1000) {
        return 'Usa entre 1 y 1000 metros.';
      }
    }
    if (value.length > 100) return 'Usa hasta 100 caracteres.';
    return null;
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final constraint = _constraint.text.trim();
    final rule = (
      type: widget.type,
      required: _required,
      minimum: _required ? int.parse(_minimum.text) : 0,
      maximum: int.parse(_maximum.text),
      constraints: {
        if (constraint.isNotEmpty) _constraintKey: constraint,
        if (widget.type == 'PHOTO' && _requireLocation)
          'requireGeolocation': 'true',
      },
    );
    Navigator.pop(context, rule);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_evidenceTypes[widget.type] ?? widget.type),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Obligatoria'),
            value: _required,
            onChanged: (value) => setState(() => _required = value),
          ),
          if (_required)
            TextFormField(
              controller: _minimum,
              decoration: const InputDecoration(labelText: 'Cantidad mínima'),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (text) {
                final count = int.tryParse(text ?? '');
                return count == null || count < 1 || count > 10
                    ? 'Usa entre 1 y 10.'
                    : null;
              },
            ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _maximum,
            decoration: const InputDecoration(labelText: 'Cantidad máxima'),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            validator: (text) {
              final max = int.tryParse(text ?? '');
              final min = _required ? int.tryParse(_minimum.text) ?? 1 : 1;
              return max == null || max < min || max > 10
                  ? 'Usa entre $min y 10.'
                  : null;
            },
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _constraint,
            decoration: InputDecoration(labelText: _constraintLabel),
            validator: _validateConstraint,
          ),
          if (widget.type == 'PHOTO')
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Exigir ubicación'),
              value: _requireLocation,
              onChanged: (value) => setState(() => _requireLocation = value),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _save, child: const Text('Guardar regla')),
    ],
  );
}
