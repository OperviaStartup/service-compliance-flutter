import 'package:flutter/material.dart';

import '../../../core/format/lima_time.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/async_state_view.dart';
import '../data/compliance_report_repository.dart';

class ComplianceReportPage extends StatefulWidget {
  const ComplianceReportPage({super.key, required this.repository});

  final ComplianceReportRepository repository;

  @override
  State<ComplianceReportPage> createState() => _ComplianceReportPageState();
}

class _ComplianceReportPageState extends State<ComplianceReportPage> {
  late DateTimeRange _period;
  late Future<ComplianceReport> _report;
  ReportService? _service;

  @override
  void initState() {
    super.initState();
    final now = limaWallTime(DateTime.now());
    _period = DateTimeRange(
      start: DateTime(now.year, now.month, now.day - 6),
      end: DateTime(now.year, now.month, now.day),
    );
    _report = _generate();
  }

  Future<ComplianceReport> _generate() => widget.repository.generate(
    fromDate: _period.start,
    toDate: _period.end,
    serviceId: _service?.id,
  );

  void _reload() {
    final report = _generate();
    setState(() {
      _report = report;
    });
  }

  Future<void> _pickPeriod() async {
    final now = DateTime.now();
    final period = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
      initialDateRange: _period,
      helpText: 'Periodo del reporte',
      saveText: 'Aplicar',
      cancelText: 'Cancelar',
    );
    if (!mounted || period == null) return;
    _period = period;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: FutureBuilder<ComplianceReport>(
        future: _report,
        builder: (context, snapshot) {
          final report = snapshot.data;
          final loading = snapshot.connectionState == ConnectionState.waiting;
          final selected = _service;
          final services = {
            for (final service in report?.services ?? <ReportService>[])
              service.id: service,
          };
          if (selected != null) {
            services.putIfAbsent(selected.id, () => selected);
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Reporte de cumplimiento',
                style: theme.textTheme.headlineSmall,
              ),
              if (report != null) ...[
                const SizedBox(height: 6),
                Text('Sede: ${report.siteName}'),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.date_range_outlined),
                    label: Text(
                      '${formatCalendarDay(_period.start)} – ${formatCalendarDay(_period.end)}',
                    ),
                    onPressed: loading ? null : _pickPeriod,
                  ),
                  OutlinedButton.icon(
                    onPressed: loading ? null : _reload,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Actualizar reporte'),
                  ),
                ],
              ),
              if (services.isNotEmpty)
                DropdownButton<int?>(
                  value: _service?.id,
                  hint: const Text('Todos los servicios'),
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem<int?>(
                      child: Text('Todos los servicios'),
                    ),
                    for (final service in services.values)
                      DropdownMenuItem<int?>(
                        value: service.id,
                        child: Text(service.name),
                      ),
                  ],
                  onChanged: loading
                      ? null
                      : (id) {
                          _service = services[id];
                          _reload();
                        },
                ),
              const SizedBox(height: 16),
              if (loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: LoadingView(),
                )
              else if (snapshot.error case final Object error)
                ErrorView(
                  message: switch (error) {
                    ApiException(statusCode: 403) =>
                      'Tu cuenta no tiene acceso a este reporte.',
                    ApiException(statusCode: 404) => 'El entorno conectado todavía no ofrece el reporte de cumplimiento.',
                    ApiException(:final message) => message,
                    _ => 'No se pudo generar el reporte.',
                  },
                  onRetry: _reload,
                )
              else if (report != null) ...[
                if (report.obligations == 0)
                  const Text(
                    'No hay obligaciones para este periodo y servicio.',
                  ),
                _ReportSection('Obligaciones', [
                  ('Total de obligaciones', report.obligations),
                  ('Conforme', report.evaluations.compliant),
                  ('Excepción aceptada', report.evaluations.exceptionAccepted),
                  ('No conforme', report.evaluations.nonCompliant),
                  ('Pendientes de evaluación', report.evaluations.pending),
                  ('Sin envío', report.evaluations.withoutSubmission),
                ]),
                _ReportSection('Excepciones', [
                  ('Excepciones registradas', report.exceptions.recorded),
                  (
                    'Obligaciones afectadas',
                    report.exceptions.affectedObligations,
                  ),
                ]),
                _ReportSection('Acciones correctivas', [
                  ('Total de acciones', report.correctiveActions.total),
                  ('Abiertas', report.correctiveActions.open),
                  (
                    'Pendientes de verificación',
                    report.correctiveActions.awaitingVerification,
                  ),
                  (
                    'Vencidas entre las abiertas',
                    report.correctiveActions.overdue,
                  ),
                  ('Cerradas', report.correctiveActions.closed),
                ]),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ReportSection extends StatelessWidget {
  const _ReportSection(this.title, this.metrics);
  final String title;
  final List<(String, int)> metrics;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final (label, count) in metrics)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(child: Text(label)),
                  Text('$count'),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
