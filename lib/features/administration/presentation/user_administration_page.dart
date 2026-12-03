import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/opervia_theme.dart';
import '../../../core/format/lima_time.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/async_state_view.dart';
import '../../authentication/data/auth_repository.dart';
import '../data/user_administration_repository.dart';

enum _Section { accounts, invitations }

enum _UserAction { access, status }

enum _InvitationAction { resend, cancel }

class UserAdministrationPage extends StatefulWidget {
  const UserAdministrationPage({
    super.key,
    required this.repository,
    required this.onProfile,
    required this.onPlanning,
  });

  final UserAdministrationRepository repository;
  final VoidCallback onProfile;
  final VoidCallback onPlanning;

  @override
  State<UserAdministrationPage> createState() => _UserAdministrationPageState();
}

class _UserAdministrationPageState extends State<UserAdministrationPage> {
  late Future<AdministrationOverview> _overview = widget.repository.overview();
  _Section _section = _Section.accounts;
  bool _busy = false;

  void _reload() {
    setState(() {
      _overview = widget.repository.overview();
    });
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit(AdministrationOverview view, [ManagedUser? user]) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _AccessEditor(
        repository: widget.repository,
        sites: view.sites,
        user: user,
      ),
    );
    if (!mounted) return;
    if (result != null) {
      if (user == null) setState(() => _section = _Section.invitations);
      _message(result);
    }
    _reload();
  }

  Future<void> _confirm({
    required String title,
    required String description,
    required String label,
    required Future<String> Function() change,
  }) async {
    final allowed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (!mounted || allowed != true || _busy) return;
    setState(() => _busy = true);
    try {
      final message = await change();
      if (mounted) _message(message);
    } on ApiException catch (error) {
      if (mounted) _message(_error(error));
    } finally {
      if (mounted) {
        _busy = false;
        _reload();
      }
    }
  }

  Future<void> _accountStatus(ManagedUser user) {
    final active = !user.active;
    return _confirm(
      title: active ? 'Reactivar cuenta' : 'Suspender cuenta',
      description: active
          ? '${user.fullName} podrá volver a ingresar y ocupará un cupo.'
          : 'Se cerrarán las sesiones de ${user.fullName} y su cupo quedará disponible.',
      label: active ? 'Reactivar' : 'Suspender',
      change: () async {
        await widget.repository.setActive(user, active);
        return active ? 'Cuenta reactivada.' : 'Cuenta suspendida.';
      },
    );
  }

  Future<void> _manageInvitation(
    PendingInvitation invitation,
    _InvitationAction action,
  ) {
    final resend = action == _InvitationAction.resend;
    return _confirm(
      title: resend ? 'Reenviar invitación' : 'Cancelar invitación',
      description: resend
          ? 'Se solicitará un nuevo enlace de activación para ${invitation.email}.'
          : 'Se invalidará la invitación de ${invitation.email} y se liberará su cupo.',
      label: resend ? 'Reenviar' : 'Cancelar invitación',
      change: () async {
        if (resend) {
          final status = await widget.repository.resend(invitation);
          return _deliveryMessage(status);
        }
        await widget.repository.cancel(invitation);
        return 'Invitación cancelada.';
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Administración'),
      actions: [
        IconButton(
          tooltip: 'Planes de servicio',
          onPressed: widget.onPlanning,
          icon: const Icon(Icons.event_note_outlined),
        ),
        IconButton(
          tooltip: 'Actualizar administración',
          onPressed: _busy ? null : _reload,
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: 'Perfil',
          onPressed: widget.onProfile,
          icon: const Icon(Icons.account_circle_outlined),
        ),
      ],
    ),
    body: OperviaContent(
      child: SafeArea(
        top: false,
        child: FutureBuilder<AdministrationOverview>(
          future: _overview,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              return ErrorView(
                message: error is ApiException
                    ? _error(error)
                    : 'No se pudo cargar la administración.',
                onRetry: _reload,
              );
            }
            final view = snapshot.requireData;
            final siteNames = {
              for (final site in view.sites) site.id: site.name,
            };
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _SeatsCard(view.seats),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                  label: const Text('Invitar usuario'),
                  onPressed:
                      !_busy &&
                          view.seats.available > 0 &&
                          view.sites.isNotEmpty
                      ? () => _edit(view)
                      : null,
                ),
                if (view.sites.isEmpty)
                  const Text('La empresa no tiene sedes habilitadas.'),
                const SizedBox(height: 14),
                if (_busy) const LinearProgressIndicator(),
                SegmentedButton<_Section>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _Section.accounts,
                      label: Text('Usuarios'),
                    ),
                    ButtonSegment(
                      value: _Section.invitations,
                      label: Text('Invitaciones'),
                    ),
                  ],
                  selected: {_section},
                  onSelectionChanged: (value) =>
                      setState(() => _section = value.single),
                ),
                const SizedBox(height: 12),
                if (_section == _Section.accounts) ...[
                  if (view.users.isEmpty)
                    const Text('No hay usuarios en esta empresa.'),
                  for (final user in view.users)
                    _EntryCard(
                      name: user.fullName,
                      details: [
                        user.email,
                        '${user.role.label} · ${siteNames[user.siteId] ?? 'Sede ${user.siteId}'}',
                        user.active ? 'Activa' : 'Suspendida',
                      ],
                      trailing: user.id == view.administratorId
                          ? null
                          : PopupMenuButton<_UserAction>(
                              tooltip: 'Acciones de ${user.fullName}',
                              enabled: !_busy,
                              onSelected: (action) => switch (action) {
                                _UserAction.access => _edit(view, user),
                                _UserAction.status => _accountStatus(user),
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: _UserAction.access,
                                  enabled: view.sites.isNotEmpty,
                                  child: const Text('Cambiar rol o sede'),
                                ),
                                PopupMenuItem(
                                  value: _UserAction.status,
                                  child: Text(
                                    user.active
                                        ? 'Suspender cuenta'
                                        : 'Reactivar cuenta',
                                  ),
                                ),
                              ],
                            ),
                    ),
                ] else ...[
                  if (view.invitations.isEmpty)
                    const Text('No hay invitaciones pendientes.'),
                  for (final invitation in view.invitations)
                    _EntryCard(
                      name: invitation.fullName,
                      details: [
                        invitation.email,
                        '${invitation.role.label} · ${siteNames[invitation.siteId] ?? 'Sede ${invitation.siteId}'}',
                        _deliveryLabel(invitation.deliveryStatus),
                        'Vence el ${formatLimaDateTime(invitation.expiresAt)} (Lima)',
                      ],
                      trailing: PopupMenuButton<_InvitationAction>(
                        tooltip:
                            'Acciones de invitación de ${invitation.fullName}',
                        enabled: !_busy,
                        onSelected: (action) =>
                            _manageInvitation(invitation, action),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: _InvitationAction.resend,
                            child: Text('Reenviar invitación'),
                          ),
                          PopupMenuItem(
                            value: _InvitationAction.cancel,
                            child: Text('Cancelar invitación'),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _SeatsCard extends StatelessWidget {
  const _SeatsCard(this.seats);

  final SeatUsage seats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final availability = seats.available == 1 ? 'disponible' : 'disponibles';
    final accounts = seats.activeUsers == 1
        ? 'cuenta activa'
        : 'cuentas activas';
    final reservations = seats.pendingInvitations == 1 ? 'reserva' : 'reservas';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text('Cupos contratados', style: theme.textTheme.titleMedium),
            if (seats.subscribed)
              Text(
                '${seats.available} $availability de ${seats.limit}',
                style: theme.textTheme.headlineSmall,
              ),
            Text(
              '${seats.activeUsers} $accounts · ${seats.pendingInvitations} $reservations',
            ),
            if (!seats.subscribed)
              const Text('La empresa aún no tiene suscripción.')
            else if (!seats.activeSubscription)
              const Text('La suscripción no está activa.')
            else if (seats.available == 0)
              Text(
                'No hay cupos disponibles para otra invitación.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
          ],
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.name, required this.details, this.trailing});

  final String name;
  final List<String> details;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Card(
      child: ListTile(
        title: Text(name),
        subtitle: Text(details.join('\n')),
        trailing: trailing,
      ),
    ),
  );
}

class _AccessEditor extends StatefulWidget {
  const _AccessEditor({
    required this.repository,
    required this.sites,
    required this.user,
  });

  final UserAdministrationRepository repository;
  final List<SiteOption> sites;
  final ManagedUser? user;

  @override
  State<_AccessEditor> createState() => _AccessEditorState();
}

class _AccessEditorState extends State<_AccessEditor> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _document = TextEditingController();
  late AccountRole? _role = widget.user?.role;
  late int? _siteId = widget.sites.any((site) => site.id == widget.user?.siteId)
      ? widget.user?.siteId
      : widget.sites.length == 1
      ? widget.sites.single.id
      : null;
  bool _saving = false;
  String? _errorText;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _document.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final user = widget.user;
    if (user != null && user.role == _role && user.siteId == _siteId) {
      setState(() => _errorText = 'El rol y la sede ya coinciden.');
      return;
    }
    setState(() {
      _saving = true;
      _errorText = null;
    });
    try {
      final String result;
      if (user == null) {
        final status = await widget.repository.invite(
          fullName: _name.text.trim(),
          email: _email.text.trim(),
          documentNumber: _document.text,
          role: _role!,
          siteId: _siteId!,
        );
        result = _deliveryMessage(status);
      } else {
        await widget.repository.updateAccess(
          user,
          role: _role!,
          siteId: _siteId!,
        );
        result = 'Acceso actualizado.';
      }
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = _error(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final invite = widget.user == null;
    return AlertDialog(
      title: Text(invite ? 'Invitar usuario' : 'Cambiar rol o sede'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            if (invite) ...[
              TextFormField(
                controller: _name,
                enabled: !_saving,
                maxLength: 255,
                decoration: const InputDecoration(
                  labelText: 'Nombre completo',
                  counterText: '',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Ingresa el nombre.'
                    : null,
              ),
              TextFormField(
                controller: _email,
                enabled: !_saving,
                maxLength: 255,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo',
                  counterText: '',
                ),
                validator: (value) =>
                    value == null || !value.trim().contains('@')
                    ? 'Ingresa un correo válido.'
                    : null,
              ),
              TextFormField(
                controller: _document,
                enabled: !_saving,
                maxLength: 8,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'DNI',
                  counterText: '',
                ),
                validator: (value) => value?.length == 8
                    ? null
                    : 'Ingresa los ocho dígitos del DNI.',
              ),
            ],
            DropdownButtonFormField<AccountRole>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Rol'),
              isExpanded: true,
              items: [
                for (final role in AccountRole.values)
                  DropdownMenuItem(value: role, child: Text(role.label)),
              ],
              validator: (role) => role == null ? 'Selecciona un rol.' : null,
              onChanged: _saving ? null : (role) => _role = role,
            ),
            DropdownButtonFormField<int>(
              initialValue: _siteId,
              decoration: const InputDecoration(labelText: 'Sede'),
              isExpanded: true,
              items: [
                for (final site in widget.sites)
                  DropdownMenuItem(
                    value: site.id,
                    child: Text(site.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              validator: (id) => id == null ? 'Selecciona una sede.' : null,
              onChanged: _saving ? null : (site) => _siteId = site,
            ),
            if (_errorText case final String error)
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(
            _saving
                ? 'Guardando…'
                : invite
                ? 'Enviar invitación'
                : 'Guardar acceso',
          ),
        ),
      ],
    );
  }
}

String _deliveryLabel(String status) => switch (status) {
  'SENT' => 'Correo enviado',
  'FAILED' => 'Falló el envío del correo',
  'PENDING' => 'Envío pendiente',
  _ => 'Estado de envío sin confirmar',
};

String _deliveryMessage(String status) =>
    'Invitación pendiente de activar. ${_deliveryLabel(status)}.';

String _error(ApiException error) => switch (error.code) {
  'SEAT_LIMIT_REACHED' =>
    'No hay cupos disponibles. Revisa las cuentas activas y las invitaciones.',
  'SUBSCRIPTION_INACTIVE' => 'La suscripción de la empresa no está activa.',
  'SUBSCRIPTION_NOT_FOUND' => 'La empresa no tiene suscripción.',
  'INVITATION_ALREADY_PENDING' =>
    'Ya hay una invitación pendiente para este correo o DNI.',
  _ when error.statusCode == 403 =>
    'Tu cuenta no tiene permiso para esta operación.',
  _ when error.statusCode == 404 =>
    'Esta API todavía no ofrece la vista de administración.',
  _ when error.statusCode == 409 =>
    'El estado de la cuenta o de la invitación cambió. Actualiza la vista.',
  _ => error.message,
};
