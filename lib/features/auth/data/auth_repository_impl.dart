import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import '../../../core/error/exceptions.dart';
import '../../../core/network/interceptors/auth_interceptor.dart';
import '../../../core/storage/token_storage.dart';
import '../../../core/utils/result.dart';
import '../domain/auth_repository.dart';
import 'auth_dtos.dart';
import 'auth_remote_data_source.dart';

class AuthRepositoryImpl implements AuthRepository, AccessTokenProvider {
  AuthRepositoryImpl({
    required AuthRemoteDataSource remote,
    required TokenStorage storage,
    this.demoPhone = '+971500000000',
    this.refreshLeeway = const Duration(seconds: 30),
  })  : _remote = remote,
        _storage = storage;

  final AuthRemoteDataSource _remote;
  final TokenStorage _storage;

  final String demoPhone;
  final Duration refreshLeeway;

  StoredTokens? _tokens;
  bool _loaded = false;
  Future<String?>? _refreshing;

  Future<StoredTokens?> _current() async {
    if (!_loaded) {
      _tokens = await _storage.read();
      _loaded = true;
    }
    return _tokens;
  }

  Future<StoredTokens> _persist(AuthTokensDto dto) async {
    final tokens = StoredTokens(
      accessToken: dto.accessToken,
      refreshToken: dto.refreshToken,
      expiresAt: clock.now().add(dto.expiresIn),
      userId: dto.userId,
      userName: dto.userName,
    );
    _tokens = tokens;
    _loaded = true;
    await _storage.write(tokens);
    return tokens;
  }

  @override
  Future<Result<AuthUser>> ensureSignedIn() => guardResult(() async {
        var tokens = await _current();
        if (tokens == null) {
          tokens = await _persist(await _remote.login(phone: demoPhone));
        } else if (_isExpiring(tokens)) {
          final refreshed = await refreshAccessToken();
          if (refreshed == null) throw const UnauthorizedException();
          tokens = _tokens!;
        }
        return AuthUser(id: tokens.userId, name: tokens.userName);
      });

  @override
  Future<void> signOut() async {
    _tokens = null;
    await _storage.clear();
  }

  bool _isExpiring(StoredTokens tokens) =>
      clock.now().isAfter(tokens.expiresAt.subtract(refreshLeeway));

  @override
  Future<String?> accessToken() async {
    final tokens = await _current();
    if (tokens == null) return null;
    if (_isExpiring(tokens)) return refreshAccessToken();
    return tokens.accessToken;
  }

  @override
  Future<String?> refreshAccessToken() {
    // Single-flight: concurrent 401s share one refresh request.
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<String?> _doRefresh() async {
    final tokens = await _current();
    try {
      if (tokens != null) {
        return (await _persist(await _remote.refresh(tokens.refreshToken))).accessToken;
      }
    } on NetworkException {
      return null; // Offline: keep the session, the request will be retried.
    } on RequestTimeoutException {
      return null;
    } on UnauthorizedException {
      debugPrint('[auth] refresh token rejected; signing in again');
    } on ServerException catch (e) {
      debugPrint('[auth] refresh failed: ${e.code}');
    }
    try {
      // Mock auth: silently sign the demo rider back in. A real app would
      // route the user to the login screen here.
      return (await _persist(await _remote.login(phone: demoPhone))).accessToken;
    } on NetworkException {
      return null;
    } on RequestTimeoutException {
      return null;
    } on AppException {
      await signOut();
      return null;
    }
  }
}
