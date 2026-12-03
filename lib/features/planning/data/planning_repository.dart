import '../../../core/network/api_client.dart';
import '../../authentication/data/auth_repository.dart';

typedef NamedOption = ({int id, String name});
typedef PlanSummary = ({
  int id,
  int serviceId,
  int siteId,
  DateTime start,
  DateTime end,
  String state,
  int businessVersion,
});
typedef PlanningOverview = ({
  List<NamedOption> services,
  List<NamedOption> sites,
  List<PlanSummary> plans,
});
typedef PlanDetail = ({
  PlanSummary plan,
  int version,
  DateTime? activatedAt,
  int? supersedesId,
  List<ObligationDefinition> definitions,
});
typedef ObligationDefinition = ({
  int id,
  int version,
  String activity,
  String instructions,
  String acceptanceCriteria,
  String recurrence,
  DateTime? occurrence,
  int interval,
  Set<String> days,
  String startTime,
  int duration,
  List<EvidenceRule> evidence,
});
typedef EvidenceRule = ({
  String type,
  bool required,
  int minimum,
  int maximum,
  Map<String, String> constraints,
});
typedef AssignableObligation = ({
  int id,
  String title,
  int? operatorId,
  DateTime? startsAt,
  DateTime dueAt,
  int version,
});
typedef AssignmentPageData = ({
  List<NamedOption> operators,
  List<AssignableObligation> obligations,
  int? nextAfterId,
});

class PlanningRepository {
  const PlanningRepository(this._api, this._auth);
  final ApiClient _api;
  final AuthRepository _auth;
  static const _plans = '/api/v1/service-plans';
  static const _obligations = '/api/v1/obligations';
  static const _invalid = ApiException(
    'La API devolvió datos de planificación inválidos.',
  );

  Future<PlanningOverview> overview() async {
    final data = await _get(_plans);
    if (data case {
      'services': final List<Object?> services,
      'sites': final List<Object?> sites,
      'plans': final List<Object?> plans,
    }) {
      return (
        services: services.map(_option).toList(),
        sites: sites.map(_option).toList(),
        plans: plans.map(_summary).toList(),
      );
    }
    throw _invalid;
  }

  Future<PlanDetail> detail(int id) async {
    final responses = await Future.wait([
      _get('$_plans/$id'),
      _get(_definitions(id)),
    ]);
    if (responses case [
      {
        'version': final int version,
        'activatedAt': final String? activation,
        'supersedesPlanId': final int? supersedesId,
      },
      final List<Object?> definitions,
    ]) {
      return (
        plan: _summary(responses.first),
        version: version,
        activatedAt: activation == null ? null : _date(activation),
        supersedesId: supersedesId,
        definitions: definitions.map(_definition).toList(),
      );
    }
    throw _invalid;
  }

  Future<int> createDraft({
    required int serviceId,
    required int siteId,
    required DateTime start,
    required DateTime end,
    required String idempotencyKey,
  }) async {
    final data = await _auth.authorized(
      (token) => _api.post(
        _plans,
        token: token,
        idempotencyKey: idempotencyKey,
        body: {
          'serviceId': serviceId,
          'siteId': siteId,
          'startDate': planningDate(start),
          'endDate': planningDate(end),
        },
      ),
    );
    if (data case {'id': final int id}) return id;
    throw _invalid;
  }

  Future<void> saveDefinition(
    int planId,
    int siteId,
    ObligationDefinition draft, {
    required bool creating,
  }) async {
    final body = {
      'siteId': siteId,
      'activity': draft.activity,
      'instructions': draft.instructions,
      'acceptanceCriteria': draft.acceptanceCriteria,
      'recurrenceType': draft.recurrence,
      'occurrenceDate': switch (draft.occurrence) {
        final date? => planningDate(date),
        null => null,
      },
      'recurrenceInterval': draft.interval,
      'daysOfWeek': draft.days.toList(),
      'localStartTime': draft.startTime,
      'windowDurationMinutes': draft.duration,
      'evidenceRequirements': [
        for (final rule in draft.evidence)
          {
            'type': rule.type,
            'required': rule.required,
            'minimumCount': rule.minimum,
            'maximumCount': rule.maximum,
            'constraints': rule.constraints,
          },
      ],
      if (!creating) 'expectedVersion': draft.version,
    };
    final path = _definitions(planId);
    await _auth.authorized(
      (token) => creating
          ? _api.post(path, body: body, token: token)
          : _api.put('$path/${draft.id}', body: body, token: token),
    );
  }

  Future<void> activate(PlanDetail detail) => _post(
    '$_plans/${detail.plan.id}/activate',
    {'expectedVersion': detail.version},
  );

  Future<int> amend(PlanDetail detail) async {
    final data = await _post('$_plans/${detail.plan.id}/amendments', {
      'expectedVersion': detail.version,
    });
    if (data case {'id': final int id}) return id;
    throw _invalid;
  }

  Future<int> generate(int id, DateTime from, DateTime to) async {
    final data = await _post('$_plans/$id/obligations/generate', {
      'fromDate': planningDate(from),
      'toDate': planningDate(to),
    });
    if (data case {'generated': final int count}) return count;
    throw _invalid;
  }

  Future<AssignmentPageData> assignments({int? afterId}) async {
    final data = await _get(
      '$_obligations/assignments${afterId == null ? '' : '?afterId=$afterId'}',
    );
    if (data case {
      'operators': final List<Object?> operators,
      'obligations': final List<Object?> obligations,
      'nextAfterId': final int? nextAfterId,
    }) {
      return (
        operators: operators.map(_option).toList(),
        obligations: obligations.map(_assignable).toList(),
        nextAfterId: nextAfterId,
      );
    }
    throw _invalid;
  }

  Future<void> assign(
    AssignableObligation obligation,
    int operatorId,
    String reason,
  ) async {
    await _auth.authorized(
      (token) => _api.put(
        '$_obligations/${obligation.id}/assignment',
        token: token,
        body: {
          'operatorId': operatorId,
          'reason': reason,
          'expectedVersion': obligation.version,
        },
      ),
    );
  }

  String _definitions(int id) => '$_plans/$id/obligation-definitions';
  Future<Object?> _get(String path) =>
      _auth.authorized((token) => _api.get(path, token: token));
  Future<Object?> _post(String path, Object body) =>
      _auth.authorized((token) => _api.post(path, token: token, body: body));

  static NamedOption _option(Object? data) => switch (data) {
    {'id': final int id, 'name': final String name} => (id: id, name: name),
    _ => throw _invalid,
  };

  static PlanSummary _summary(Object? data) => switch (data) {
    {
      'id': final int id,
      'serviceId': final int serviceId,
      'siteId': final int siteId,
      'startDate': final String start,
      'endDate': final String end,
      'state': final String state,
      'businessVersion': final int version,
    } =>
      (
        id: id,
        serviceId: serviceId,
        siteId: siteId,
        start: _date(start),
        end: _date(end),
        state: state,
        businessVersion: version,
      ),
    _ => throw _invalid,
  };

  static ObligationDefinition _definition(Object? data) => switch (data) {
    {
      'id': final int id,
      'version': final int version,
      'activity': final String activity,
      'instructions': final String instructions,
      'acceptanceCriteria': final String acceptance,
      'recurrenceType': final String recurrence,
      'occurrenceDate': final String? occurrence,
      'recurrenceInterval': final int interval,
      'daysOfWeek': final List<Object?> days,
      'localStartTime': final String start,
      'windowDurationMinutes': final int duration,
      'evidenceRequirements': final List<Object?> evidence,
    } =>
      (
        id: id,
        version: version,
        activity: activity,
        instructions: instructions,
        acceptanceCriteria: acceptance,
        recurrence: recurrence,
        occurrence: occurrence == null ? null : _date(occurrence),
        interval: interval,
        days: {
          for (final day in days)
            if (day is String) day else throw _invalid,
        },
        startTime: start,
        duration: duration,
        evidence: evidence.map(_evidence).toList(),
      ),
    _ => throw _invalid,
  };

  static EvidenceRule _evidence(Object? data) => switch (data) {
    {
      'type': final String type,
      'required': final bool required,
      'minimumCount': final int min,
      'maximumCount': final int max,
      'constraints': final Map<Object?, Object?> constraints,
    } =>
      (
        type: type,
        required: required,
        minimum: min,
        maximum: max,
        constraints: constraints.map((key, value) {
          if (key is String && value is String) return MapEntry(key, value);
          throw _invalid;
        }),
      ),
    _ => throw _invalid,
  };

  static AssignableObligation _assignable(Object? data) => switch (data) {
    {
      'id': final int id,
      'title': final String title,
      'operatorId': final int? operatorId,
      'startsAt': final String? startsAt,
      'dueAt': final String dueAt,
      'assignmentVersion': final int version,
    } =>
      (
        id: id,
        title: title,
        operatorId: operatorId,
        startsAt: startsAt == null ? null : _date(startsAt),
        dueAt: _date(dueAt),
        version: version,
      ),
    _ => throw _invalid,
  };

  static DateTime _date(String value) =>
      DateTime.tryParse(value) ?? (throw _invalid);
}

String planningDate(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
