import 'dart:typed_data';

import '../../../core/network/api_client.dart';
import '../../authentication/data/auth_repository.dart';

typedef AssigneeOption = ({int id, String name});
typedef CorrectiveSummary = ({
  int id,
  int assigneeId,
  String? assigneeName,
  String description,
  String targetDate,
  String status,
});
typedef CaseCorrectives = ({
  bool canAssign,
  List<AssigneeOption> assignees,
  List<CorrectiveSummary> actions,
});
typedef CorrectiveEvent = ({String state, String? reason, String occurredAt});
typedef CorrectiveSubmission = ({
  int number,
  String details,
  String submittedAt,
  List<int> evidenceIds,
});
typedef CorrectiveDetail = ({
  CorrectiveSummary summary,
  String state,
  int version,
  List<CorrectiveEvent> events,
  List<CorrectiveSubmission> submissions,
});

enum CorrectiveDecision {
  returnAttention('return'),
  verify('verify');

  const CorrectiveDecision(this.path);
  final String path;
}

class CorrectiveRepository {
  const CorrectiveRepository(this._api, this._auth);

  final ApiClient _api;
  final AuthRepository _auth;

  Future<CaseCorrectives> forCase(int caseId) async {
    final response = await _get(_casePath(caseId));
    if (response case {
      'canAssign': final bool canAssign,
      'assignees': final List<Object?> assignees,
      'actions': final List<Object?> actions,
    }) {
      return (
        canAssign: canAssign,
        assignees: [
          for (final assignee in assignees)
            switch (assignee) {
              {'id': final int id, 'name': final String name} => (
                id: id,
                name: name,
              ),
              _ => throw _invalid,
            },
        ],
        actions: actions.map(_summary).toList(),
      );
    }
    throw _invalid;
  }

  Future<CorrectiveDetail> detail(int id) async {
    final action = await _get(_actionPath(id));
    final submissions = await _get('${_actionPath(id)}/attention-submissions');
    if (action
        case {
          'state': final String state,
          'version': final int version,
          'events': final List<Object?> events,
        }
        when submissions is List<Object?>) {
      return (
        summary: _summary(action),
        state: state,
        version: version,
        events: [
          for (final event in events)
            switch (event) {
              {'toState': final String state, 'occurredAt': final String at} =>
                (
                  state: state,
                  occurredAt: at,
                  reason: (event as Map<String, Object?>)['reason'] as String?,
                ),
              _ => throw _invalid,
            },
        ],
        submissions: [
          for (final submission in submissions)
            switch (submission) {
              {
                'submissionNumber': final int number,
                'details': final String details,
                'submittedAt': final String at,
                'evidence': final List<Object?> evidence,
              } =>
                (
                  number: number,
                  details: details,
                  submittedAt: at,
                  evidenceIds: [
                    for (final photo in evidence)
                      switch (photo) {
                        {'id': final int id} => id,
                        _ => throw _invalid,
                      },
                  ],
                ),
              _ => throw _invalid,
            },
        ],
      );
    }
    throw _invalid;
  }

  Future<void> assign(
    int caseId, {
    required int assigneeId,
    required String description,
    required String targetDate,
  }) async {
    await _auth.authorized(
      (token) => _api.post(
        _casePath(caseId),
        token: token,
        body: {
          'assigneeId': assigneeId,
          'description': description,
          'targetDate': targetDate,
        },
      ),
    );
  }

  Future<void> decide(
    CorrectiveDetail action,
    CorrectiveDecision decision,
    String reason,
  ) async {
    await _auth.authorized(
      (token) => _api.post(
        '${_actionPath(action.summary.id)}/${decision.path}',
        token: token,
        body: {'expectedVersion': action.version, 'reason': reason},
      ),
    );
  }

  Future<Uint8List> photo(int actionId, int evidenceId) => _auth.authorized(
    (token) => _api.getImage(
      '${_actionPath(actionId)}/evidence/$evidenceId/content',
      token: token,
    ),
  );

  Future<Object?> _get(String path) =>
      _auth.authorized((token) => _api.get(path, token: token));

  static String _casePath(int id) =>
      '/api/v1/compliance-cases/$id/corrective-actions';
  static String _actionPath(int id) => '/api/v1/corrective-actions/$id';
  static const _invalid = ApiException(
    'La API devolvió datos de correctivas inválidos.',
  );

  static CorrectiveSummary _summary(Object? action) {
    if (action case {
      'id': final int id,
      'assigneeId': final int assigneeId,
      'description': final String description,
      'targetDate': final String targetDate,
      'status': final String status,
    }) {
      return (
        id: id,
        assigneeId: assigneeId,
        assigneeName:
            (action as Map<String, Object?>)['assigneeName'] as String?,
        description: description,
        targetDate: targetDate,
        status: status,
      );
    }
    throw _invalid;
  }
}
