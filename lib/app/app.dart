import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/network/api_client.dart';
import '../features/administration/data/user_administration_repository.dart';
import '../features/administration/presentation/user_administration_page.dart';
import '../features/authentication/data/auth_repository.dart';
import '../features/authentication/presentation/account_page.dart';
import '../features/authentication/presentation/sign_in_page.dart';
import '../features/compliance/data/compliance_review_repository.dart';
import '../features/compliance/data/case_activity_repository.dart';
import '../features/compliance/data/corrective_repository.dart';
import '../features/compliance/presentation/compliance_review_page.dart';
import '../features/obligations/data/operational_repository.dart';
import '../features/obligations/presentation/operational_page.dart';
import '../features/planning/data/planning_repository.dart';
import '../features/planning/presentation/assignments_page.dart';
import '../features/planning/presentation/planning_page.dart';
import '../features/reports/data/compliance_report_repository.dart';
import '../features/reports/presentation/compliance_report_page.dart';
import 'opervia_backdrop.dart';
import 'opervia_theme.dart';

class OperviaApp extends StatelessWidget {
  const OperviaApp({super.key, this.api});

  final ApiClient? api;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Opervia Service Compliance',
    debugShowCheckedModeBanner: false,
    theme: operviaTheme(compact: MediaQuery.sizeOf(context).width < 360),
    builder: (context, child) => OperviaBackdrop(child: child!),
    home: _HomePage(api: api),
  );
}

class _HomePage extends StatefulWidget {
  const _HomePage({required this.api});

  final ApiClient? api;

  @override
  State<_HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<_HomePage> {
  late final _api = widget.api ?? ApiClient();
  late final _auth = AuthRepository(
    _api,
    storage: widget.api == null && !kIsWeb
        ? const FlutterSecureStorage()
        : null,
    onExpired: _expireSession,
  );
  AuthSession? _session;
  int _selected = 0;
  bool _restoring = false;
  String? _restoreError;

  @override
  void initState() {
    super.initState();
    if (widget.api == null && !kIsWeb) _restore();
  }

  Future<void> _restore() async {
    setState(() {
      _restoring = true;
      _restoreError = null;
    });
    try {
      final session = await _auth.restore();
      if (mounted) setState(() => _session = session);
    } catch (_) {
      if (mounted) {
        setState(
          () => _restoreError =
              'No se pudo recuperar tu sesión. Comprueba la conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  void _expireSession() {
    if (!mounted || _restoring) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _signOut();
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  void _signOut() => setState(() {
    _session = null;
    _selected = 0;
  });

  Future<void> _openAccount(AuthSession session) async {
    final signedOut = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => AccountPage(
          repository: _auth,
          session: session,
          onSignedOut: () => Navigator.of(context).pop(true),
        ),
      ),
    );
    if (mounted && signedOut == true) _signOut();
  }

  void _openReview(int obligationId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ComplianceReviewPage(
          repository: ComplianceReviewRepository(_api, _auth),
          correctives: CorrectiveRepository(_api, _auth),
          caseActivity: CaseActivityRepository(_api, _auth),
          obligationId: obligationId,
        ),
      ),
    );
  }

  void _openPlanning() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            PlanningPage(repository: PlanningRepository(_api, _auth)),
      ),
    );
  }

  void _openAssignments() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            AssignmentsPage(repository: PlanningRepository(_api, _auth)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_restoreError case final String error) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(error, textAlign: TextAlign.center),
                TextButton(
                  onPressed: _restore,
                  child: const Text('Reintentar'),
                ),
                TextButton(
                  onPressed: () async {
                    await _auth.signOutLocally();
                    if (mounted) setState(() => _restoreError = null);
                  },
                  child: const Text('Ingresar con otra cuenta'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final session = _session;
    if (session == null) {
      return SignInPage(
        repository: _auth,
        onSignedIn: (session) => setState(() => _session = session),
      );
    }
    if (session.role == AccountRole.admin) {
      return UserAdministrationPage(
        repository: UserAdministrationRepository(_api, _auth),
        onProfile: () => _openAccount(session),
        onPlanning: _openPlanning,
      );
    }
    if (session.role != AccountRole.supervisor) {
      return AccountPage(
        repository: _auth,
        session: session,
        onSignedOut: _signOut,
      );
    }
    final section = OperationalSection.values[_selected];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Opervia'),
        actions: [
          IconButton(
            icon: const Icon(Icons.assignment_ind_outlined),
            tooltip: 'Asignaciones',
            onPressed: _openAssignments,
          ),
          IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Perfil',
            onPressed: () => _openAccount(session),
          ),
        ],
      ),
      body: OperviaContent(
        child: section == OperationalSection.reports
            ? ComplianceReportPage(
                repository: ComplianceReportRepository(_api, _auth),
              )
            : OperationalPage(
                key: ValueKey(section),
                section: section,
                repository: OperationalRepository(_api, _auth),
                onReview: _openReview,
              ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selected,
        onDestinationSelected: (index) => setState(() => _selected = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            label: 'Resumen',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            label: 'Actividades',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_open_outlined),
            label: 'Casos',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            label: 'Reportes',
          ),
        ],
      ),
    );
  }
}
