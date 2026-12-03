import '../../../core/network/api_client.dart';
import '../../authentication/data/auth_repository.dart';

typedef SeatUsage = ({
  bool subscribed,
  bool activeSubscription,
  int limit,
  int activeUsers,
  int pendingInvitations,
  int available,
});
typedef SiteOption = ({int id, String name});
typedef ManagedUser = ({
  int id,
  String fullName,
  String email,
  AccountRole role,
  int siteId,
  bool active,
});
typedef PendingInvitation = ({
  String id,
  String fullName,
  String email,
  AccountRole role,
  int siteId,
  String deliveryStatus,
  DateTime expiresAt,
});
typedef AdministrationOverview = ({
  int administratorId,
  SeatUsage seats,
  List<SiteOption> sites,
  List<ManagedUser> users,
  List<PendingInvitation> invitations,
});

class UserAdministrationRepository {
  const UserAdministrationRepository(this._api, this._auth);

  final ApiClient _api;
  final AuthRepository _auth;
  static const _invalid = ApiException(
    'La API devolvió datos de administración inválidos.',
  );

  Future<AdministrationOverview> overview() async {
    final data = await _auth.authorized(
      (token) => _api.get('/api/v1/user-administration', token: token),
    );
    if (data case {
      'administratorId': final int administratorId,
      'seats': {
        'subscribed': final bool subscribed,
        'activeSubscription': final bool activeSubscription,
        'limit': final int limit,
        'activeUsers': final int activeUsers,
        'pendingInvitations': final int reservations,
        'available': final int available,
      },
      'sites': final List<Object?> sites,
      'users': final List<Object?> users,
      'invitations': final List<Object?> invitations,
    }) {
      return (
        administratorId: administratorId,
        seats: (
          subscribed: subscribed,
          activeSubscription: activeSubscription,
          limit: limit,
          activeUsers: activeUsers,
          pendingInvitations: reservations,
          available: available,
        ),
        sites: [
          for (final site in sites)
            switch (site) {
              {'id': final int id, 'name': final String name} => (
                id: id,
                name: name,
              ),
              _ => throw _invalid,
            },
        ],
        users: users.map(_user).toList(),
        invitations: invitations.map(_invitation).toList(),
      );
    }
    throw _invalid;
  }

  Future<String> invite({
    required String fullName,
    required String email,
    required String documentNumber,
    required AccountRole role,
    required int siteId,
  }) async {
    final response = await _auth.authorized(
      (token) => _api.post(
        '/api/v1/invitations',
        body: {
          'fullName': fullName,
          'email': email,
          'documentNumber': documentNumber,
          ..._access(role, siteId),
        },
        token: token,
      ),
    );
    return _deliveryStatus(response);
  }

  Future<String> resend(PendingInvitation invitation) async {
    final response = await _auth.authorized(
      (token) =>
          _api.post('${_invitationPath(invitation)}/resend', token: token),
    );
    return _deliveryStatus(response);
  }

  Future<void> cancel(PendingInvitation invitation) => _auth.authorized(
    (token) => _api.delete(_invitationPath(invitation), token: token),
  );

  Future<void> setActive(ManagedUser user, bool active) async {
    final action = active ? 'reactivate' : 'suspend';
    await _auth.authorized(
      (token) => _api.post('/api/v1/users/${user.id}/$action', token: token),
    );
  }

  Future<void> updateAccess(
    ManagedUser user, {
    required AccountRole role,
    required int siteId,
  }) async {
    await _auth.authorized(
      (token) => _api.patch(
        '/api/v1/users/${user.id}/access',
        body: _access(role, siteId),
        token: token,
      ),
    );
  }

  static String _invitationPath(PendingInvitation invitation) =>
      '/api/v1/invitations/${Uri.encodeComponent(invitation.id)}';

  static Map<String, Object> _access(AccountRole role, int siteId) => {
    'role': role.name.toUpperCase(),
    'siteId': siteId,
  };

  static String _deliveryStatus(Object? value) {
    if (value case {'deliveryStatus': final String status}) return status;
    throw _invalid;
  }

  static AccountRole _role(String value) => AccountRole.values.firstWhere(
    (role) => role.name.toUpperCase() == value,
    orElse: () => throw _invalid,
  );

  static ManagedUser _user(Object? value) {
    if (value case {
      'id': final int id,
      'fullName': final String fullName,
      'email': final String email,
      'role': final String role,
      'siteId': final int siteId,
      'active': final bool active,
    }) {
      return (
        id: id,
        fullName: fullName,
        email: email,
        role: _role(role),
        siteId: siteId,
        active: active,
      );
    }
    throw _invalid;
  }

  static PendingInvitation _invitation(Object? value) {
    if (value case {
      'id': final String id,
      'fullName': final String fullName,
      'email': final String email,
      'role': final String role,
      'siteId': final int siteId,
      'deliveryStatus': final String status,
      'expiresAt': final String expiresAt,
    }) {
      final expires = DateTime.tryParse(expiresAt);
      if (expires != null) {
        return (
          id: id,
          fullName: fullName,
          email: email,
          role: _role(role),
          siteId: siteId,
          deliveryStatus: status,
          expiresAt: expires,
        );
      }
    }
    throw _invalid;
  }
}
