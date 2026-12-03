import 'dart:typed_data';

import '../../../core/network/api_client.dart';
import '../../authentication/data/auth_repository.dart';

class ComplianceReview {
  const ComplianceReview({
    required this.obligation,
    required this.execution,
    required this.evidence,
    required this.exceptions,
    required this.missingInformation,
    required this.reviewVersion,
    this.caseId,
    required this.caseVersion,
    required this.complete,
    required this.decision,
  });

  factory ComplianceReview.fromJson(Object? json) {
    if (json case {
      'obligation': final Map<String, Object?> obligation,
      'execution': final Map<String, Object?> execution,
      'evidence': final List<Object?> evidence,
      'exceptions': final List<Object?> exceptions,
      'missingInformation': final List<Object?> missingInformation,
    }) {
      return ComplianceReview(
        obligation: obligation,
        execution: execution,
        evidence: _rows(evidence),
        exceptions: _rows(exceptions),
        missingInformation: _rows(missingInformation),
        reviewVersion: json['reviewVersion'] is String
            ? json['reviewVersion'] as String
            : null,
        caseId: json['caseId'] is int ? json['caseId'] as int : null,
        caseVersion: json['caseVersion'] is int
            ? json['caseVersion'] as int
            : null,
        complete: json['complete'] == true,
        decision: json['decision'] is Map<String, Object?>
            ? json['decision'] as Map<String, Object?>
            : null,
      );
    }
    throw const ApiException('La API devolvió una revisión inválida.');
  }

  static List<Map<String, Object?>> _rows(List<Object?> values) => [
    for (final value in values)
      if (value is Map<String, Object?>)
        value
      else
        throw const ApiException('La revisión contiene un registro inválido.'),
  ];

  final Map<String, Object?> obligation;
  final Map<String, Object?> execution;
  final List<Map<String, Object?>> evidence;
  final List<Map<String, Object?>> exceptions;
  final List<Map<String, Object?>> missingInformation;
  final String? reviewVersion;
  final int? caseId;
  final int? caseVersion;
  final bool complete;
  final Map<String, Object?>? decision;

  bool get canEvaluate =>
      complete &&
      reviewVersion != null &&
      caseVersion != null &&
      execution['id'] is int &&
      exceptions.every((row) => row['id'] is int);
}

class ComplianceReviewRepository {
  const ComplianceReviewRepository(this._api, this._auth);

  final ApiClient _api;
  final AuthRepository _auth;

  Future<ComplianceReview> review(int obligationId) async {
    final execution = await _auth.authorized(
      (token) =>
          _api.get('/api/v1/obligations/$obligationId/execution', token: token),
    );
    if (execution case {'id': final int executionId}) {
      return ComplianceReview.fromJson(
        await _auth.authorized(
          (token) => _api.get(
            '/api/v1/compliance-reviews/executions/$executionId',
            token: token,
          ),
        ),
      );
    }
    throw const ApiException('La API devolvió una ejecución inválida.');
  }

  Future<Uint8List> photo(int evidenceId) => _auth.authorized(
    (token) =>
        _api.getImage('/api/v1/evidence/$evidenceId/content', token: token),
  );

  Future<void> evaluate(
    ComplianceReview review, {
    required bool criterionPassed,
    required Map<int, bool> exceptionsAccepted,
    required String explanation,
    required String reevaluationReason,
    int? observationId,
  }) async {
    final hasRejectedException = exceptionsAccepted.values.contains(false);
    final outcome = !criterionPassed || hasRejectedException
        ? 'NON_COMPLIANT'
        : exceptionsAccepted.isNotEmpty
        ? 'EXCEPTION_ACCEPTED'
        : 'COMPLIANT';
    await _auth.authorized(
      (token) => _api.post(
        observationId == null
            ? '/api/v1/compliance-reviews/executions/${review.execution['id']}/results'
            : '/api/v1/client-observations/$observationId/reevaluations',
        token: token,
        body: {
          'outcome': outcome,
          'reviewVersion': review.reviewVersion,
          'expectedCaseVersion': review.caseVersion,
          'criteria': [
            {
              'code': 'EJECUCION_Y_EVIDENCIA',
              'status': criterionPassed ? 'PASS' : 'FAIL',
            },
          ],
          'findings': [
            for (final entry in exceptionsAccepted.entries)
              {
                'code': 'EXCEPCION_${entry.key}',
                'description': explanation,
                'exceptionId': entry.key,
                'exceptionDisposition': entry.value ? 'ACCEPTED' : 'REJECTED',
              },
          ],
          'explanation': explanation,
          if (observationId == null && (review.caseVersion ?? 0) > 0)
            'reevaluationReason': reevaluationReason,
        },
      ),
    );
  }
}
