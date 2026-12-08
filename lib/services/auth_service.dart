import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'api_service.dart';

enum TokenRefreshStatus { refreshed, unauthorized, transientFailure }

class TokenRefreshResult {
  final TokenRefreshStatus status;
  final String? accessToken;

  const TokenRefreshResult._({required this.status, this.accessToken});

  const TokenRefreshResult.refreshed(String token)
    : this._(status: TokenRefreshStatus.refreshed, accessToken: token);

  const TokenRefreshResult.unauthorized()
    : this._(status: TokenRefreshStatus.unauthorized);

  const TokenRefreshResult.transientFailure()
    : this._(status: TokenRefreshStatus.transientFailure);

  bool get isSuccess =>
      status == TokenRefreshStatus.refreshed &&
      accessToken != null &&
      accessToken!.isNotEmpty;
}

class AuthSession {
  final int userId;
  final String name;
  final String email;
  final String accessToken;
  final String? refreshToken;

  const AuthSession({
    required this.userId,
    required this.name,
    required this.email,
    required this.accessToken,
    this.refreshToken,
  });
}

class AuthService {
  final ApiService _apiService;
  final FlutterSecureStorage _storage;
  final Map<String, Future<TokenRefreshResult>> _refreshesInFlight = {};
  Future<void> _credentialWriteQueue = Future.value();

  static const String _accessTokenKey = 'access_token';
  static const String _refreshTokenKey = 'refresh_token';
  static const String _userIdKey = 'user_id';

  AuthService({required this._apiService, FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  Future<AuthSession?> login(String email, String password) async {
    return _authenticate(
      endpoint: 'api/login',
      body: {'email': email, 'password': password},
      expectedStatus: 200,
    );
  }

  Future<AuthSession?> register(
    String name,
    String email,
    String password,
  ) async {
    return _authenticate(
      endpoint: 'api/register',
      body: {'name': name, 'email': email, 'password': password},
      expectedStatus: 201,
    );
  }

  Future<AuthSession?> _authenticate({
    required String endpoint,
    required Map<String, dynamic> body,
    required int expectedStatus,
  }) async {
    final response = await _apiService.post(endpoint, body: body);

    if (response.statusCode != expectedStatus) {
      return null;
    }

    final decoded = jsonDecode(response.body);

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid authentication response.');
    }

    final rawUser = decoded['user'];

    if (rawUser is! Map) {
      throw const FormatException('User information is missing.');
    }

    final user = Map<String, dynamic>.from(rawUser);

    final rawId = user['id'];

    final userId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');

    final accessToken = (decoded['token'] ?? decoded['access_token'])
        ?.toString();

    if (userId == null || accessToken == null || accessToken.isEmpty) {
      throw const FormatException(
        'Authentication response is missing required fields.',
      );
    }

    final rawRefresh = decoded['refresh_token']?.toString().trim();
    final refreshToken = (rawRefresh == null || rawRefresh.isEmpty)
        ? null
        : rawRefresh;

    await _saveTokens(accessToken, refreshToken, userId: userId);

    return AuthSession(
      userId: userId,
      name: user['name']?.toString() ?? '',
      email: user['email']?.toString() ?? '',
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }

  Future<bool> _saveTokens(
    String accessToken,
    String? refreshToken, {
    int? userId,
    String? expectedRefreshToken,
    String? expectedUserId,
  }) {
    final operation = _credentialWriteQueue.then((_) async {
      if (expectedRefreshToken != null) {
        final currentRefreshToken = await _storage.read(key: _refreshTokenKey);
        final currentUserId = await _storage.read(key: _userIdKey);
        if (currentRefreshToken != expectedRefreshToken ||
            currentUserId != expectedUserId) {
          return false;
        }
      }

      await _storage.write(key: _accessTokenKey, value: accessToken);

      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _storage.write(key: _refreshTokenKey, value: refreshToken);
      } else {
        await _storage.delete(key: _refreshTokenKey);
      }

      // Write the account marker last. If a login is interrupted midway, the
      // old marker makes restoreSession reject the mixed credential set.
      if (userId != null) {
        await _storage.write(key: _userIdKey, value: userId.toString());
      }
      return true;
    });
    _credentialWriteQueue = operation
        .then<void>((_) {})
        .catchError((Object _) {});
    return operation;
  }

  // Restore and migrate local credentials inside the serialized queue
  // without blocking app startup on network I/O.
  Future<AuthSession?> restoreSession(Map<String, dynamic> savedUser) {
    final rawId = savedUser['id'];
    final userId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
    if (userId == null) return Future.value(null);

    final restoredSession = _credentialWriteQueue.then((_) async {
      var accessToken = await _storage.read(key: _accessTokenKey);
      var refreshToken = await _storage.read(key: _refreshTokenKey);

      final storedUserId = await _storage.read(key: _userIdKey);
      if (storedUserId != null && storedUserId != userId.toString()) {
        // Secure storage may have been updated by a different account just
        // before the app was interrupted. Never attach that token to this
        // database profile.
        await _deleteAllTokens();
        return null;
      }

      // Migrate an old access token from SQLite if necessary.
      if (accessToken == null || accessToken.isEmpty) {
        final legacyToken = savedUser['access_token']?.toString();
        if (legacyToken != null && legacyToken.isNotEmpty) {
          await _storage.write(key: _accessTokenKey, value: legacyToken);
          accessToken = legacyToken;
        }
      }

      // Migrate the old refresh token.
      if (refreshToken == null || refreshToken.isEmpty) {
        final legacyRefresh = savedUser['refresh_token']?.toString();
        if (legacyRefresh != null && legacyRefresh.isNotEmpty) {
          await _storage.write(key: _refreshTokenKey, value: legacyRefresh);
          refreshToken = legacyRefresh;
        }
      }

      final hasAccess = accessToken != null && accessToken.isNotEmpty;
      final hasRefresh = refreshToken != null && refreshToken.isNotEmpty;
      if (!hasAccess && !hasRefresh) {
        return null;
      }

      if (storedUserId != userId.toString()) {
        await _storage.write(key: _userIdKey, value: userId.toString());
      }

      return AuthSession(
        userId: userId,
        name: savedUser['name']?.toString() ?? '',
        email: savedUser['email']?.toString() ?? '',
        accessToken: accessToken ?? '',
        refreshToken: refreshToken,
      );
    });

    _credentialWriteQueue = restoredSession
        .then<void>((_) {})
        .catchError((Object _) {});
    return restoredSession;
  }

  Future<void> _deleteAllTokens() async {
    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
    await _storage.delete(key: _userIdKey);
  }

  Future<String?> refreshAccessToken({String? failedToken}) async {
    final result = await refreshAccessTokenWithStatus(failedToken: failedToken);
    return result.accessToken;
  }

  Future<TokenRefreshResult> refreshAccessTokenWithStatus({
    String? failedToken,
  }) async {
    final userId = await _storage.read(key: _userIdKey);
    final storedAccessToken = await _storage.read(key: _accessTokenKey);
    if (failedToken != null &&
        failedToken.isNotEmpty &&
        storedAccessToken != null &&
        storedAccessToken.isNotEmpty &&
        storedAccessToken != failedToken) {
      // Another isolate (for example the background service) already refreshed
      // and persisted a newer access token; adopt it without consuming the
      // rotating refresh token again.
      return TokenRefreshResult.refreshed(storedAccessToken);
    }

    final refreshToken = await _storage.read(key: _refreshTokenKey);
    if (refreshToken == null || refreshToken.isEmpty) {
      return const TokenRefreshResult.unauthorized();
    }

    final refreshKey = '${userId ?? ''}:$refreshToken';
    final existing = _refreshesInFlight[refreshKey];
    if (existing != null) return existing;

    final future = _performRefresh(
      refreshToken,
      userId,
      failedToken: failedToken,
    );
    _refreshesInFlight[refreshKey] = future;
    return future.whenComplete(() {
      if (identical(_refreshesInFlight[refreshKey], future)) {
        _refreshesInFlight.remove(refreshKey);
      }
    });
  }

  Future<TokenRefreshResult> _adoptStoredTokenIfRotated({
    required String refreshTokenSent,
    required String? expectedUserId,
    String? failedToken,
  }) async {
    final currentRefreshToken = await _storage.read(key: _refreshTokenKey);
    final currentUserId = await _storage.read(key: _userIdKey);
    final latestAccessToken = await _storage.read(key: _accessTokenKey);
    final tokenRotated =
        currentRefreshToken != null && currentRefreshToken != refreshTokenSent;
    final accessUpdated =
        failedToken != null &&
        failedToken.isNotEmpty &&
        latestAccessToken != null &&
        latestAccessToken.isNotEmpty &&
        latestAccessToken != failedToken;

    if (currentUserId == expectedUserId &&
        latestAccessToken != null &&
        latestAccessToken.isNotEmpty &&
        (tokenRotated || accessUpdated)) {
      return TokenRefreshResult.refreshed(latestAccessToken);
    }
    return const TokenRefreshResult.unauthorized();
  }

  Future<TokenRefreshResult> _performRefresh(
    String refreshToken,
    String? userId, {
    String? failedToken,
  }) async {
    try {
      final response = await _apiService.post(
        'api/refresh',
        body: {'refresh_token': refreshToken},
        token: refreshToken,
      );

      if (response.statusCode == 401 || response.statusCode == 403) {
        // If another isolate rotated the refresh token while this request was
        // in flight, adopt its newer credentials instead of logging out.
        return _adoptStoredTokenIfRotated(
          refreshTokenSent: refreshToken,
          expectedUserId: userId,
          failedToken: failedToken,
        );
      }
      if (response.statusCode != 200) {
        return const TokenRefreshResult.transientFailure();
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const TokenRefreshResult.transientFailure();
      }

      final newAccessToken = (decoded['token'] ?? decoded['access_token'])
          ?.toString();
      if (newAccessToken == null || newAccessToken.isEmpty) {
        return const TokenRefreshResult.transientFailure();
      }

      final rawRefresh = decoded['refresh_token']?.toString().trim();
      final newRefreshToken = (rawRefresh != null && rawRefresh.isNotEmpty)
          ? rawRefresh
          : refreshToken;

      final currentRefreshToken = await _storage.read(key: _refreshTokenKey);
      final currentUserId = await _storage.read(key: _userIdKey);
      if (currentRefreshToken != refreshToken || currentUserId != userId) {
        final adopted = await _adoptStoredTokenIfRotated(
          refreshTokenSent: refreshToken,
          expectedUserId: userId,
          failedToken: failedToken,
        );
        return adopted.isSuccess
            ? adopted
            : const TokenRefreshResult.transientFailure();
      }

      final saved = await _saveTokens(
        newAccessToken,
        newRefreshToken,
        expectedRefreshToken: refreshToken,
        expectedUserId: userId,
      );
      if (!saved) {
        final adopted = await _adoptStoredTokenIfRotated(
          refreshTokenSent: refreshToken,
          expectedUserId: userId,
          failedToken: failedToken,
        );
        return adopted.isSuccess
            ? adopted
            : const TokenRefreshResult.transientFailure();
      }
      return TokenRefreshResult.refreshed(newAccessToken);
    } catch (_) {
      return const TokenRefreshResult.transientFailure();
    }
  }

  Future<void> clearTokens() async {
    final operation = _credentialWriteQueue.then((_) => _deleteAllTokens());
    _credentialWriteQueue = operation.catchError((Object _) {});
    await operation;
  }
}
