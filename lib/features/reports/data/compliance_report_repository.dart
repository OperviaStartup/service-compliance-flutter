import '../../../core/network/api_client.dart';
import '../../authentication/data/auth_repository.dart';

typedef ReportService = ({int id, String name});

class ComplianceReport {
  const ComplianceReport({
    required this.siteName,
    required this.services,
    required this.obligations,
    required this.evaluations,
    required this.exceptions,
    required this.correctiveActions,
  });

  factory ComplianceReport.fromJson(Object? json) {
    if (json case {
      'report': {
        'siteName': final String siteName,
        'services': final List<Object?> services,
        'obligations': final int obligations,
        'evaluations': {
          'compliant': final int compliant,
          'exceptionAccepted': final int exceptionAccepted,
          'nonCompliant': final int nonCompliant,
          'pending': final int pending,
          'withoutSubmission': final int withoutSubmission,
        },
        'exceptions': {
          'recorded': final int recorded,
          'affectedObligations': final int affectedObligations,
        },
        'correctiveActions': {
          'total': final int totalActions,
          'open': final int openActions,
          'awaitingVerification': final int awaitingVerification,
          'closed': final int closedActions,
          'overdue': final int overdueActions,
        },
      },
    }) {
      return ComplianceReport(
        siteName: siteName,
        services: services.map(_service).toList(),
        obligations: obligations,
        evaluations: (
          compliant: compliant,
          exceptionAccepted: exceptionAccepted,
          nonCompliant: nonCompliant,
          pending: pending,
          withoutSubmission: withoutSubmission,
        ),
        exceptions: (
          recorded: recorded,
          affectedObligations: affectedObligations,
        ),
        correctiveActions: (
          total: totalActions,
          open: openActions,
          awaitingVerification: awaitingVerification,
          closed: closedActions,
          overdue: overdueActions,
        ),
      );
    }
    throw const ApiException(
      'La API devolvió un reporte de cumplimiento inválido.',
    );
  }

  static ReportService _service(Object? value) {
    if (value case {'id': final int id, 'name': final String name}) {
      return (id: id, name: name);
    }
    throw const ApiException('La API devolvió un servicio inválido.');
  }

  final String siteName;
  final List<ReportService> services;
  final int obligations;
  final ({
    int compliant,
    int exceptionAccepted,
    int nonCompliant,
    int pending,
    int withoutSubmission,
  })
  evaluations;
  final ({int recorded, int affectedObligations}) exceptions;
  final ({
    int total,
    int open,
    int awaitingVerification,
    int closed,
    int overdue,
  })
  correctiveActions;
}

class ComplianceReportRepository {
  const ComplianceReportRepository(this._api, this._auth);

  final ApiClient _api;
  final AuthRepository _auth;

  Future<ComplianceReport> generate({
    required DateTime fromDate,
    required DateTime toDate,
    int? serviceId,
  }) async {
    final path = Uri(
      path: '/api/v1/operational-obligations/compliance-report',
      queryParameters: {
        'fromDate': fromDate.toIso8601String().split('T').first,
        'toDate': toDate.toIso8601String().split('T').first,
        if (serviceId != null) 'serviceId': '$serviceId',
      },
    );
    return ComplianceReport.fromJson(
      await _auth.authorized(
        (token) => _api.get(path.toString(), token: token),
      ),
    );
  }
}
