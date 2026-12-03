import '../../../core/network/api_client.dart';
import '../../authentication/data/auth_repository.dart';

enum ObservationOrigin {
  email('EMAIL', 'Correo'),
  phone('PHONE', 'Teléfono'),
  siteVisit('SITE_VISIT', 'Visita a la sede'),
  other('OTHER', 'Otro');

  const ObservationOrigin(this.code, this.label);
  final String code;
  final String label;

  static ObservationOrigin parse(String code) =>
      values.firstWhere((origin) => origin.code == code, orElse: () => other);
}

typedef CaseObservation = ({
  int id,
  int caseId,
  String seriesId,
  int revision,
  String description,
  ObservationOrigin origin,
  DateTime observedDate,
  DateTime recordedAt,
  String? amendmentReason,
});

typedef CaseEvent = ({
  String id,
  String type,
  DateTime occurredAt,
  String actorKind,
  int? actorId,
  Map<String, Object?> attributes,
});

typedef CaseHistoryPageResult = ({List<CaseEvent> events, String? nextCursor});

class CaseActivityRepository {
  const CaseActivityRepository(this._api, this._auth);

  final ApiClient _api;
  final AuthRepository _auth;

  Future<CaseHistoryPageResult> history(int caseId, {String? cursor}) async {
    final path = Uri(
      path: '/api/v1/compliance-cases/$caseId/timeline',
      queryParameters: {'limit': '20', 'cursor': ?cursor},
    ).toString();
    final response = await _auth.authorized(
      (token) => _api.get(path, token: token),
    );
    if (response case {
      'items': final List<Object?> items,
      'hasMore': final bool hasMore,
    }) {
      final next = response['nextCursor'];
      if (hasMore && (next is! String || next.isEmpty || next == cursor)) {
        throw const ApiException('El historial devolvió una página inválida.');
      }
      final events = items.map(_event).toList();
      return (events: events, nextCursor: hasMore ? next as String : null);
    }
    throw const ApiException('No se pudo leer el historial del caso.');
  }

  Future<List<CaseObservation>> observations(int caseId) async {
    final response = await _auth.authorized(
      (token) => _api.get(_observationsPath(caseId), token: token),
    );
    if (response is List<Object?>) return response.map(_observation).toList();
    throw const ApiException('No se pudieron leer las observaciones del caso.');
  }

  Future<CaseObservation> recordObservation(
    int caseId, {
    required String description,
    required ObservationOrigin origin,
    required DateTime date,
    CaseObservation? previous,
    String? reason,
  }) async {
    final path = previous == null
        ? _observationsPath(caseId)
        : '/api/v1/client-observations/${previous.id}/amendments';
    final response = await _auth.authorized(
      (token) => _api.post(
        path,
        token: token,
        body: {
          'description': description,
          'origin': origin.code,
          'observedDate': date.toIso8601String().substring(0, 10),
          if (previous != null) 'expectedRevision': previous.revision,
          if (previous != null) 'reason': reason,
        },
      ),
    );
    return _observation(response);
  }

  static String _observationsPath(int id) =>
      '/api/v1/compliance-cases/$id/observations';

  static CaseEvent _event(Object? value) {
    if (value case {
      'eventId': final String id,
      'eventType': final String type,
      'occurredAt': final String time,
      'actor': final Map<String, Object?> actor,
      'attributes': final Map<String, Object?> attributes,
    }) {
      final date = DateTime.tryParse(time);
      final kind = actor['kind'];
      if (date != null && kind is String) {
        return (
          id: id,
          type: type,
          occurredAt: date,
          actorKind: kind,
          actorId: actor['userId'] is int ? actor['userId'] as int : null,
          attributes: attributes,
        );
      }
    }
    throw const ApiException('El historial contiene un evento inválido.');
  }

  static CaseObservation _observation(Object? value) {
    if (value case {
      'id': final int id,
      'caseId': final int caseId,
      'seriesId': final String seriesId,
      'revision': final int revision,
      'description': final String description,
      'origin': final String origin,
      'observedDate': final String observedDate,
      'recordedAt': final String recordedAt,
    }) {
      final observed = DateTime.tryParse(observedDate);
      final recorded = DateTime.tryParse(recordedAt);
      if (observed != null && recorded != null) {
        return (
          id: id,
          caseId: caseId,
          seriesId: seriesId,
          revision: revision,
          description: description,
          origin: ObservationOrigin.parse(origin),
          observedDate: observed,
          recordedAt: recorded,
          amendmentReason: value['amendmentReason'] is String
              ? value['amendmentReason'] as String
              : null,
        );
      }
    }
    throw const ApiException('La API devolvió una observación inválida.');
  }
}
