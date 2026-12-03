import 'package:flutter/material.dart';

import '../../../app/opervia_theme.dart';
import '../../../core/format/lima_time.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/async_state_view.dart';
import '../data/case_activity_repository.dart';
import '../data/compliance_review_repository.dart';
import '../data/corrective_repository.dart';
import 'correctives_page.dart';
import 'evidence_photo.dart';
import 'case_history_page.dart';
import 'case_observations_page.dart';

class ComplianceReviewPage extends StatefulWidget {
  const ComplianceReviewPage({
    super.key,
    required this.repository,
    required this.obligationId,
    required this.correctives,
    required this.caseActivity,
  });

  final ComplianceReviewRepository repository;
  final int obligationId;
  final CorrectiveRepository correctives;
  final CaseActivityRepository caseActivity;

  @override
  State<ComplianceReviewPage> createState() => _ComplianceReviewPageState();
}

class _ComplianceReviewPageState extends State<ComplianceReviewPage> {
  late Future<ComplianceReview> _review;

  @override
  void initState() {
    super.initState();
    _review = widget.repository.review(widget.obligationId);
  }

  void _reload() {
    setState(() {
      _review = widget.repository.review(widget.obligationId);
    });
  }

  Future<void> _openObservations(
    int caseId,
    String title,
    bool canEvaluate,
  ) async {
    final observation = await Navigator.of(context).push<CaseObservation>(
      MaterialPageRoute(
        builder: (_) => CaseObservationsPage(
          caseId: caseId,
          caseTitle: title,
          canEvaluate: canEvaluate,
          repository: widget.caseActivity,
        ),
      ),
    );
    if (!mounted || observation == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _ObservationEvaluationPage(
          obligationId: widget.obligationId,
          observation: observation,
          repository: widget.repository,
        ),
      ),
    );
    if (mounted && saved == true) _reload();
  }

  void _showPhoto(int id) => showEvidencePhoto(
    context,
    widget.repository.photo(id),
    description: 'Fotografía de la ejecución',
  );

  String _time(Object? timestamp) {
    final date = timestamp is String ? DateTime.tryParse(timestamp) : null;
    return date == null ? 'Sin registro' : '${formatLimaDateTime(date)} (Lima)';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Revisar ejecución')),
    body: OperviaContent(
      child: SafeArea(
        top: false,
        child: FutureBuilder<ComplianceReview>(
          future: _review,
          builder: (context, snapshot) {
            if (snapshot.error case final Object error) {
              return ErrorView(
                message: switch (error) {
                  ApiException(statusCode: 404) =>
                    'La ejecución no existe o está fuera de tu alcance.',
                  ApiException(statusCode: 409) =>
                    'La ejecución aún no está disponible para revisión.',
                  ApiException(:final message) => message,
                  _ => 'No se pudo cargar la revisión.',
                },
                onRetry: _reload,
              );
            }
            final review = snapshot.data;
            if (review == null ||
                snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            final execution = review.execution;
            final operator = execution['operator'];
            final title =
                review.obligation['title']?.toString() ?? 'Obligación';
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(title, style: Theme.of(context).textTheme.headlineSmall),
                if (review.obligation['siteName'] case final String site)
                  Text(site),
                _ReviewSection(
                  title: 'Ejecución declarada',
                  children: [
                    if (operator case {'fullName': final String name})
                      Text(name),
                    Text(
                      'Resultado declarado · ${switch (execution['result']) {
                        'COMPLETED' => 'Completada',
                        'PARTIAL' => 'Parcial',
                        'BLOCKED' => 'Bloqueada',
                        final String value => value,
                        _ => 'Sin registro',
                      }}',
                    ),
                    Text('Inicio · ${_time(execution['startedAt'])}'),
                    Text('Envío · ${_time(execution['submittedAt'])}'),
                    if (execution['notes'] case final String notes
                        when notes.trim().isNotEmpty)
                      Text(notes),
                  ],
                ),
                _ReviewSection(
                  title: 'Evidencias',
                  children: [
                    if (review.evidence.isEmpty)
                      const Text('Sin evidencia registrada.'),
                    for (final row in review.evidence)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(switch (row['type']) {
                          'PHOTO' => 'Fotografía',
                          'QR_CODE' => 'Código QR',
                          'SIGNATURE' => 'Firma',
                          'LOCATION' => 'Ubicación',
                          final String value => value,
                          _ => 'Evidencia',
                        }),
                        subtitle: Text(
                          [
                            if (row['textValue'] case final String value) value,
                            if (row['latitude'] != null &&
                                row['longitude'] != null)
                              '${row['latitude']}, ${row['longitude']}',
                            _time(row['capturedAt'] ?? row['createdAt']),
                          ].join('\n'),
                        ),
                        trailing: switch (row) {
                          {'id': final int id, 'contentPath': String()} =>
                            IconButton(
                              tooltip: 'Ver fotografía',
                              onPressed: () => _showPhoto(id),
                              icon: const Icon(Icons.photo_outlined),
                            ),
                          _ => null,
                        },
                      ),
                  ],
                ),
                _ReviewSection(
                  title: 'Excepciones',
                  children: [
                    if (review.exceptions.isEmpty)
                      const Text('Sin excepciones registradas.'),
                    for (final row in review.exceptions)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(row['reason']?.toString() ?? 'Excepción'),
                        subtitle: Text(
                          [
                            if (row['description'] case final String value)
                              value,
                            _time(row['reportedAt']),
                          ].join('\n'),
                        ),
                      ),
                  ],
                ),
                if (review.missingInformation.isNotEmpty)
                  _ReviewSection(
                    title: 'Información faltante',
                    children: [
                      for (final row in review.missingInformation)
                        Text(
                          '${row['category']} · ${row['code']} · '
                          '${row['actualCount']} de ${row['expectedCount']}',
                        ),
                    ],
                  ),
                if (review.decision case {
                  'outcome': final String outcome,
                  'explanation': final String explanation,
                })
                  _ReviewSection(
                    title: 'Resultado vigente',
                    children: [
                      Text(switch (outcome) {
                        'COMPLIANT' => 'Conforme',
                        'EXCEPTION_ACCEPTED' => 'Excepción aceptada',
                        'NON_COMPLIANT' => 'No conforme',
                        _ => outcome,
                      }),
                      Text(explanation),
                      if (review.caseId case final int caseId) ...[
                        OutlinedButton.icon(
                          icon: const Icon(Icons.assignment_outlined),
                          label: const Text('Gestionar correctivas'),
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => CorrectivesPage(
                                caseId: caseId,
                                repository: widget.correctives,
                                caseTitle: title,
                              ),
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.comment_outlined),
                          label: const Text('Observaciones del cliente'),
                          onPressed: () => _openObservations(
                            caseId,
                            title,
                            review.canEvaluate,
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.history),
                          label: const Text('Historial del caso'),
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => CaseHistoryPage(
                                caseId: caseId,
                                caseTitle: title,
                                repository: widget.caseActivity,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                if (review.canEvaluate)
                  _EvaluationForm(
                    key: ValueKey((review.reviewVersion, review.caseVersion)),
                    review: review,
                    repository: widget.repository,
                    onSaved: _reload,
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _ObservationEvaluationPage extends StatefulWidget {
  const _ObservationEvaluationPage({
    required this.obligationId,
    required this.observation,
    required this.repository,
  });

  final int obligationId;
  final CaseObservation observation;
  final ComplianceReviewRepository repository;

  @override
  State<_ObservationEvaluationPage> createState() =>
      _ObservationEvaluationPageState();
}

class _ObservationEvaluationPageState
    extends State<_ObservationEvaluationPage> {
  late Future<ComplianceReview> _review = widget.repository.review(
    widget.obligationId,
  );

  void _reload() {
    setState(() {
      _review = widget.repository.review(widget.obligationId);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Reevaluar caso')),
    body: OperviaContent(
      child: SafeArea(
        top: false,
        child: FutureBuilder<ComplianceReview>(
          future: _review,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            final review = snapshot.data;
            if (review == null) {
              final error = snapshot.error;
              return ErrorView(
                message: error is ApiException
                    ? error.message
                    : 'No se pudo actualizar la revisión.',
                onRetry: _reload,
              );
            }
            if (!review.canEvaluate ||
                review.caseId != widget.observation.caseId) {
              return const ErrorView(
                message:
                    'La reevaluación no está disponible para esta revisión.',
              );
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _ReviewSection(
                  title: 'Observación de origen',
                  children: [
                    Text(widget.observation.description),
                    Text(
                      '${widget.observation.origin.label} · Revisión ${widget.observation.revision}',
                    ),
                  ],
                ),
                _EvaluationForm(
                  review: review,
                  repository: widget.repository,
                  observationId: widget.observation.id,
                  onSaved: () => Navigator.of(context).pop(true),
                  onReload: _reload,
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _EvaluationForm extends StatefulWidget {
  const _EvaluationForm({
    super.key,
    required this.review,
    required this.repository,
    required this.onSaved,
    this.onReload,
    this.observationId,
  });

  final ComplianceReview review;
  final ComplianceReviewRepository repository;
  final VoidCallback onSaved;
  final VoidCallback? onReload;
  final int? observationId;

  @override
  State<_EvaluationForm> createState() => _EvaluationFormState();
}

class _EvaluationFormState extends State<_EvaluationForm> {
  final _form = GlobalKey<FormState>();
  final _explanation = TextEditingController();
  final _reason = TextEditingController();
  final _exceptions = <int, bool>{};
  bool? _criterionPassed;
  bool _saving = false;
  bool _stale = false;
  bool _sourceUnavailable = false;
  String? _error;

  bool get _isReevaluation => (widget.review.caseVersion ?? 0) > 0;

  @override
  void dispose() {
    _explanation.dispose();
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
      await widget.repository.evaluate(
        widget.review,
        criterionPassed: _criterionPassed!,
        exceptionsAccepted: _exceptions,
        explanation: _explanation.text.trim(),
        reevaluationReason: _reason.text.trim(),
        observationId: widget.observationId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Evaluación registrada.')));
      widget.onSaved();
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _stale = error.statusCode == 409;
          _sourceUnavailable =
              error.code == 'OBSERVATION_ALREADY_EVALUATED' ||
              error.code == 'OBSERVATION_NOT_LATEST';
          _error = switch (error.code) {
            'OBSERVATION_ALREADY_EVALUATED' =>
              'Esta versión de la observación ya se usó en una evaluación.',
            'OBSERVATION_NOT_LATEST' => 'La observación tiene una corrección posterior. Selecciona la versión vigente.',
            _ when _stale =>
              'La revisión cambió. Actualízala antes de evaluar.',
            _ => error.message,
          };
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Completa este campo.' : null;

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: _ReviewSection(
      title: _isReevaluation
          ? 'Reevaluar cumplimiento'
          : 'Evaluar cumplimiento',
      children: [
        DropdownButtonFormField<bool>(
          decoration: const InputDecoration(labelText: 'Ejecución y evidencia'),
          items: const [
            DropdownMenuItem(value: true, child: Text('Cumple')),
            DropdownMenuItem(value: false, child: Text('No cumple')),
          ],
          onChanged: _saving ? null : (value) => _criterionPassed = value,
          validator: (value) => value == null ? 'Selecciona una opción.' : null,
        ),
        for (final exception in widget.review.exceptions)
          DropdownButtonFormField<bool>(
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Impedimento #${exception['id']}',
            ),
            items: const [
              DropdownMenuItem(value: true, child: Text('Aceptar impedimento')),
              DropdownMenuItem(
                value: false,
                child: Text('Rechazar impedimento'),
              ),
            ],
            onChanged: _saving
                ? null
                : (value) {
                    if (value != null) {
                      _exceptions[exception['id'] as int] = value;
                    }
                  },
            validator: (value) =>
                value == null ? 'Selecciona una opción.' : null,
          ),
        TextFormField(
          controller: _explanation,
          enabled: !_saving,
          maxLines: 3,
          maxLength: widget.review.exceptions.isEmpty ? 4000 : 2000,
          decoration: const InputDecoration(
            labelText: 'Sustento de la decisión',
          ),
          validator: _required,
        ),
        if (_isReevaluation && widget.observationId == null)
          TextFormField(
            controller: _reason,
            enabled: !_saving,
            maxLength: 2000,
            decoration: const InputDecoration(
              labelText: 'Motivo de reevaluación',
            ),
            validator: _required,
          ),
        if (_error case final String error) Text(error),
        if (_stale && !_sourceUnavailable)
          TextButton(
            onPressed: widget.onReload ?? widget.onSaved,
            child: const Text('Actualizar revisión'),
          ),
        FilledButton(
          onPressed: _saving || _stale ? null : _save,
          child: Text(_saving ? 'Guardando…' : 'Registrar evaluación'),
        ),
      ],
    ),
  );
}

class _ReviewSection extends StatelessWidget {
  const _ReviewSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            ...children,
          ],
        ),
      ),
    ),
  );
}
