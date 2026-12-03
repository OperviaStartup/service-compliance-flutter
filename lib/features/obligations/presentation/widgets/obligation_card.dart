import 'package:flutter/material.dart';

import '../../data/operational_repository.dart';

class ObligationCard extends StatelessWidget {
  const ObligationCard({super.key, required this.obligation, this.onReview});

  final OperationalObligation obligation;
  final ValueChanged<int>? onReview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (background, foreground) = switch (obligation.status) {
      OperationalStatus.assigned => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      OperationalStatus.inProgress => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      OperationalStatus.submitted => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      OperationalStatus.excepted => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      OperationalStatus.overdue => (
        colors.errorContainer,
        colors.onErrorContainer,
      ),
    };
    final operator = obligation.operator?.trim();
    final review = onReview;
    final canReview = obligation.reviewReady && review != null;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: canReview ? true : null,
        child: InkWell(
          onTap: canReview ? () => review(obligation.id) : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Obligación #${obligation.id}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(obligation.activity, style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Text(
                        obligation.status.label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: foreground,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Sede: ${obligation.site}'),
                if (operator != null && operator.isNotEmpty)
                  Text('Responsable: $operator'),
                Text('Vence: ${_formatLima(obligation.dueAt)} (Lima)'),
                if (obligation.status == OperationalStatus.excepted &&
                    !obligation.reviewReady) ...[
                  const SizedBox(height: 8),
                  const Text('Pendiente de envío'),
                ],
                if (canReview) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'Revisar evidencia',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Mostrar la hora de la operación aunque el dispositivo use otra zona.
  static String _formatLima(DateTime instant) {
    final lima = instant.toUtc().subtract(const Duration(hours: 5));
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    return '${twoDigits(lima.day)}/${twoDigits(lima.month)}/${lima.year} '
        '${twoDigits(lima.hour)}:${twoDigits(lima.minute)}';
  }
}
