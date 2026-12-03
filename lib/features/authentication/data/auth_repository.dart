import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_client.dart';

enum AccountRole {
  supervisor('Supervisor'),
  admin('Administrador'),
  operator('Operario');

  const AccountRole(this.label);
  final String label;
}

class AuthSession {
  const AuthSession({
    required this.token,
    required this.refreshToken,
    required this.name,
    required this.email,
    required this.role,
  });

  factory AuthSession.fromJson(Object? json) {
    if (json
        case {
          'token': final String token,
          'refreshToken': final String refreshToken,
          'fullName': final String name,
          'email': final String email,
          'role': final String role,
        }
        when token.isNotEmpty && refreshToken.isNotEmpty) {
      return AuthSession(
        token: token,
        refreshToken: refreshToken,
        name: name,
        email: email,
        role: switch (role) {
          'SUPERVISOR' => AccountRole.supervisor,
          'ADMIN' => AccountRole.admin,
          'OPERATOR' => AccountRole.operator,
          _ => throw const ApiException(
            'El servidor devolvió un rol desconocido.',
          ),
        },
      );
    }
    throw const ApiException('La API devolvió una sesión inválida.');
  }

  final String token;
  final String refreshToken;
  final String name;
  final String email;
  final AccountRole role;

  Map<String, Object> toJson() => {
    'token': token,
    'refreshToken': refreshToken,
    'fullName': name,
    'email': email,
    'role': role.name.toUpperCase(),
  };
}

class AuthRepository {
  AuthRepository(this._api, {this.storage, this.onExpired});

  final ApiClient _api;
  final FlutterSecureStorage? storage;
  final void Function()? onExpired;
  static const _key = 'opervia.auth.session';
  AuthSession? _active;
  Future<AuthSession>? _refreshing;
  int _sessionGeneration = 0;
  bool _closing = false;

  Future<AuthSession?> restore() async {
    final saved = await _withStorage(() async => storage?.read(key: _key));
    if (saved == null) return null;
    try {
      _active = AuthSession.fromJson(jsonDecode(saved));
    } on FormatException {
      await _forgetSession();
      return null;
    } on ApiException {
      await _forgetSession();
      return null;
    }
    try {
      return await _renew(_active!, _sessionGeneration);
    } on ApiException {
      if (_active == null) return null;
      rethrow;
    }
  }

  Future<AuthSession> signIn(String identifier, String password) async {
    final result = await _api.post(
      '/api/v1/auth/login',
      body: {'identifier': identifier, 'password': password},
    );
    final session = AuthSession.fromJson(result);
    await _persist(session);
    _sessionGeneration++;
    _active = session;
    return session;
  }

  Future<void> activateInvitation(String token, String password) async {
    await _api.post(
      '/api/v1/invitations/accept',
      body: {'token': token, 'password': password},
    );
  }

  Future<T> authorized<T>(Future<T> Function(String token) request) async {
    final session = _active;
    final generation = _sessionGeneration;
    if (session == null || _closing) {
      throw const ApiException('Inicia sesión.', statusCode: 401);
    }
    try {
      return await request(session.token);
    } on ApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      final renewed = await _renew(session, generation);
      try {
        return await request(renewed.token);
      } on ApiException catch (retryError) {
        if (retryError.statusCode == 401 && identical(_active, renewed)) {
          await _forgetSession();
          onExpired?.call();
        }
        rethrow;
      }
    }
  }

  Future<AuthSession> _renew(AuthSession expired, int generation) async {
    final active = _active;
    if (active == null || generation != _sessionGeneration || _closing) {
      throw const ApiException('Inicia sesión.', statusCode: 401);
    }
    if (!identical(active, expired)) return active;
    final pending = _refreshing;
    if (pending != null) return pending;
    final future = _rotate(expired, generation);
    _refreshing = future;
    try {
      return await future;
    } finally {
      _refreshing = null;
    }
  }

  Future<AuthSession> _rotate(AuthSession expired, int generation) async {
    final Object? result;
    try {
      result = await _api.post(
        '/api/v1/auth/refresh',
        body: {'refreshToken': expired.refreshToken},
      );
    } on ApiException catch (error) {
      if (generation == _sessionGeneration &&
          (error.statusCode == 401 || error.statusCode == 403)) {
        await _forgetSession();
        onExpired?.call();
      }
      rethrow;
    }
    if (generation != _sessionGeneration) {
      throw const ApiException('Inicia sesión.', statusCode: 401);
    }
    final renewed = AuthSession.fromJson(result);
    _active = renewed;
    await _persist(renewed);
    return renewed;
  }

  Future<void> _persist(AuthSession session) => _withStorage(() async {
    await storage?.write(key: _key, value: jsonEncode(session.toJson()));
  });

  Future<T> _withStorage<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } on PlatformException {
      throw const ApiException('No se pudo acceder al almacenamiento seguro.');
    }
  }

  Future<void> _forgetSession() async {
    _sessionGeneration++;
    _active = null;
    await _withStorage(() async {
      await storage?.delete(key: _key);
    });
  }

  Future<void> signOut(AuthSession session) async {
    _closing = true;
    try {
      await _waitForRefresh();
      await _api.post(
        '/api/v1/auth/logout',
        body: {'refreshToken': (_active ?? session).refreshToken},
      );
      await _forgetSession();
    } finally {
      _closing = false;
    }
  }

  Future<void> _waitForRefresh() async {
    final pending = _refreshing;
    if (pending != null) {
      try {
        await pending;
      } on ApiException {
        // Use the last available session to request revocation.
      }
    }
  }

  Future<void> signOutLocally() async {
    _closing = true;
    try {
      await _waitForRefresh();
      await _forgetSession();
    } finally {
      _closing = false;
    }
  }
}
