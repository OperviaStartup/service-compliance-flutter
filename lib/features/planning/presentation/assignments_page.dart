import 'package:flutter/material.dart';

import '../../../app/opervia_theme.dart';
import '../../../core/format/lima_time.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/async_state_view.dart';
import '../data/planning_repository.dart';
import 'planning_feedback.dart';

class AssignmentsPage extends StatefulWidget {
  const AssignmentsPage({super.key, required this.repository});
  final PlanningRepository repository;

  @override
  State<AssignmentsPage> createState() => _AssignmentsPageState();
}

class _AssignmentsPageState extends State<AssignmentsPage> {
  final _previousPages = <int?>[];
  int? _cursor;
  late Future<AssignmentPageData> _future = widget.repository.assignments();

  void _load(int? cursor) => setState(() {
    _cursor = cursor;
    _future = widget.repository.assignments(afterId: _cursor);
  });

  Future<void> _assign(
    AssignableObligation obligation,
    List<NamedOption> operators,
  ) async {
    final assigned = await showDialog<bool>(
      context: context,
      builder: (_) => _AssignmentDialog(
        repository: widget.repository,
        obligation: obligation,
        operators: operators,
      ),
    );
    if (!mounted || assigned == null) return;
    if (assigned) planningMessage(context, 'Asignación guardada.');
    _load(_cursor);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Asignaciones'),
      actions: [
        IconButton(
          tooltip: 'Actualizar asignaciones',
          onPressed: () => _load(_cursor),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: OperviaContent(
      child: SafeArea(
        top: false,
        child: FutureBuilder<AssignmentPageData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              return ErrorView(
                message: planningError(snapshot.error),
                onRetry: () => _load(_cursor),
              );
            }
            final data = snapshot.requireData;
            final names = {
              for (final operator in data.operators) operator.id: operator.name,
            };
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Trabajo por asignar o reasignar',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (data.obligations.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No hay obligaciones sin iniciar en esta página.',
                    ),
                  ),
                if (data.operators.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('No hay operarios activos en esta sede.'),
                  ),
                for (final obligation in data.obligations)
                  Card(
                    child: ListTile(
                      leading: Icon(
                        obligation.operatorId == null
                            ? Icons.person_add_outlined
                            : Icons.person_outline,
                      ),
                      title: Text(obligation.title),
                      subtitle: Text(
                        [
                          if (obligation.operatorId case final id?)
                            names[id] ?? 'Operario #$id'
                          else
                            'Sin operario',
                          'Vence ${formatLimaDateTime(obligation.dueAt)}',
                        ].join('\n'),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap:
                          data.operators.any(
                            (operator) => operator.id != obligation.operatorId,
                          )
                          ? () => _assign(obligation, data.operators)
                          : null,
                    ),
                  ),
                if (_previousPages.isNotEmpty)
                  OutlinedButton(
                    onPressed: () => _load(_previousPages.removeLast()),
                    child: const Text('Página anterior'),
                  ),
                if (data.nextAfterId case final next?)
                  OutlinedButton(
                    onPressed: () {
                      _previousPages.add(_cursor);
                      _load(next);
                    },
                    child: const Text('Página siguiente'),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _AssignmentDialog extends StatefulWidget {
  const _AssignmentDialog({
    required this.repository,
    required this.obligation,
    required this.operators,
  });
  final PlanningRepository repository;
  final AssignableObligation obligation;
  final List<NamedOption> operators;

  @override
  State<_AssignmentDialog> createState() => _AssignmentDialogState();
}

class _AssignmentDialogState extends State<_AssignmentDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  int? _operatorId;
  String? _error;
  bool _busy = false;
  bool _conflict = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.assign(
        widget.obligation,
        _operatorId!,
        _reason.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = planningError(error);
          _conflict = error is ApiException && error.statusCode == 409;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(
        widget.obligation.operatorId == null
            ? 'Asignar obligación'
            : 'Reasignar obligación',
      ),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.obligation.title),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Operario'),
              items: [
                for (final operator in widget.operators)
                  if (operator.id != widget.obligation.operatorId)
                    DropdownMenuItem(
                      value: operator.id,
                      child: Text(operator.name),
                    ),
              ],
              onChanged: _busy || _conflict ? null : (id) => _operatorId = id,
              validator: (id) => id == null ? 'Selecciona un operario.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reason,
              enabled: !_busy && !_conflict,
              maxLength: 2000,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Motivo'),
              validator: (reason) => reason == null || reason.trim().isEmpty
                  ? 'Escribe el motivo.'
                  : null,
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
          onPressed: _busy
              ? null
              : () => Navigator.pop(context, _conflict ? false : null),
          child: Text(_conflict ? 'Actualizar lista' : 'Cancelar'),
        ),
        if (!_conflict)
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Guardando…' : 'Confirmar asignación'),
          ),
      ],
    ),
  );
}
