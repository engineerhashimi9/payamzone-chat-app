import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'api_service.dart';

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
  Future<String?>? _refreshInFlight;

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

    final refreshToken = decoded['refresh_token']?.toString();

    await _saveTokens(accessToken, refreshToken, userId: userId);

    return AuthSession(
      userId: userId,
      name: user['name']?.toString() ?? '',
      email: user['email']?.toString() ?? '',
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }

  Future<void> _saveTokens(
    String accessToken,
    String? refreshToken, {
    int? userId,
  }) async {
    await _storage.write(key: _accessTokenKey, value: accessToken);

    if (userId != null) {
      await _storage.write(key: _userIdKey, value: userId.toString());
    }

    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _storage.write(key: _refreshTokenKey, value: refreshToken);
    } else {
      await _storage.delete(key: _refreshTokenKey);
    }
  }

  // Restore the session and migrate old SQLite tokens.
  Future<AuthSession?> restoreSession(Map<String, dynamic> savedUser) async {
    var accessToken = await _storage.read(key: _accessTokenKey);

    var refreshToken = await _storage.read(key: _refreshTokenKey);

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

    if (accessToken == null || accessToken.isEmpty) {
      return null;
    }

    final rawId = savedUser['id'];

    final userId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');

    if (userId == null) return null;

    final storedUserId = await _storage.read(key: _userIdKey);
    if (storedUserId != userId.toString()) {
      await _storage.write(key: _userIdKey, value: userId.toString());
    }

    return AuthSession(
      userId: userId,
      name: savedUser['name']?.toString() ?? '',
      email: savedUser['email']?.toString() ?? '',
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }

  Future<String?> refreshAccessToken() {
    final existing = _refreshInFlight;
    if (existing != null) return existing;

    final future = _performRefresh();
    _refreshInFlight = future;
    return future.whenComplete(() {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
    });
  }

  Future<String?> _performRefresh() async {
    final refreshToken = await _storage.read(key: _refreshTokenKey);
    if (refreshToken == null || refreshToken.isEmpty) {
      return null;
    }

    try {
      final response = await _apiService.post(
        'api/refresh',
        body: {'refresh_token': refreshToken},
        token: refreshToken,
      );

      if (response.statusCode != 200) {
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }

      final newAccessToken = (decoded['token'] ?? decoded['access_token'])
          ?.toString();
      if (newAccessToken == null || newAccessToken.isEmpty) {
        return null;
      }

      final newRefreshToken =
          decoded['refresh_token']?.toString() ?? refreshToken;

      await _saveTokens(newAccessToken, newRefreshToken);
      return newAccessToken;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearTokens() async {
    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
    await _storage.delete(key: _userIdKey);
  }
}
