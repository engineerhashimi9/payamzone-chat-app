import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';

import 'services/api_service.dart';
import 'services/auth_service.dart';
import 'services/socket_service.dart';

class MessagePage {
  final List<Map<String, dynamic>> messages;
  final bool hasMore;

  const MessagePage({required this.messages, required this.hasMore});
}

class Network {
  int? _id;
  String _token = "";
  bool _hasRefreshToken = false;
  String _name = "";
  String _email = "";

  final _messageController =
      StreamController<List<Map<String, dynamic>>>.broadcast();
  final _incomingMessageController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _incomingRoomController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _roomController =
      StreamController<List<Map<String, dynamic>>>.broadcast();
  final List<Map<String, dynamic>> _messages = [];
  final List<Map<String, dynamic>> _rooms = [];
  late AuthService _authService;

  final InternetConnection _internetChecker = InternetConnection();

  StreamSubscription<InternetStatus>? _internetSubscription;
  final _internetStatusController = StreamController<bool>.broadcast();
  final _sessionExpiredController = StreamController<void>.broadcast();
  bool? _hasInternet;
  bool _disposed = false;
  Timer? _socketAuthRetryTimer;

  final SocketService _socketService = SocketService();

  late final StreamSubscription<Map<String, dynamic>>
  _socketMessageSubscription;
  late final StreamSubscription<Map<String, dynamic>> _socketRoomSubscription;
  late final StreamSubscription<String> _socketAuthRejectedSubscription;
  late final ApiService _apiService = ApiService(baseUrl: _baseUrl);

  int? get activeRoomId => _socketService.activeRoomId;
  Stream<void> get sessionExpiredStream => _sessionExpiredController.stream;
  Stream<Map<String, dynamic>> get incomingRoomStream =>
      _incomingRoomController.stream;
  Stream<void> get roomSyncStream => _socketService.roomSyncStream;

  Network() {
    _socketMessageSubscription = _socketService.messageStream.listen((message) {
      _addMessage(message);
    });

    _socketRoomSubscription = _socketService.roomStream.listen((room) {
      _addRoom(room);
    });
    _socketAuthRejectedSubscription = _socketService.authRejectedStream.listen((
      rejectedToken,
    ) {
      if (_token != rejectedToken) return;
      unawaited(_handleSocketAuthRejected(rejectedToken));
    });
    _authService = AuthService(apiService: _apiService);

    _startInternetMonitoring();
  }

  void _startInternetMonitoring() {
    _internetSubscription = _internetChecker.onStatusChange.listen((status) {
      _updateInternetStatus(status == InternetStatus.connected);
    });

    _checkInitialInternet();
  }

  Future<void> _checkInitialInternet() async {
    try {
      final connected = await _internetChecker.hasInternetAccess;

      _updateInternetStatus(connected);
    } catch (_) {
      _updateInternetStatus(false);
    }
  }

  void _updateInternetStatus(bool connected) {
    if (_hasInternet == connected) return;

    _hasInternet = connected;

    if (!_internetStatusController.isClosed) {
      _internetStatusController.add(connected);
    }

    if (connected && isAuthenticated) {
      connectToServer();
    }
  }

  bool? get hasInternet => _hasInternet;

  Stream<bool> get internetStatusStream => _internetStatusController.stream;

  bool get isSocketConnected => _socketService.isConnected;

  Stream<bool> get socketStatusStream => _socketService.statusStream;

  Future<bool> checkInternet() async {
    final connected = await _internetChecker.hasInternetAccess;

    _updateInternetStatus(connected);

    return connected;
  }

  static const String _baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://chat-app-server-l77o.onrender.com',
  );
  Future<bool> createUser(String name, String email, String password) async {
    final session = await _authService.register(name, email, password);

    if (session == null) return false;

    _applySession(session);

    connectToServer();

    return true;
  }

  Future<bool> loginUser(String email, String password) async {
    final session = await _authService.login(email, password);
    if (session == null) return false;

    _applySession(session);

    connectToServer();

    return true;
  }

  void _applySession(AuthSession session) {
    _id = session.userId;
    _name = session.name;
    _email = session.email;

    _token = session.accessToken;
    _hasRefreshToken =
        session.refreshToken != null && session.refreshToken!.isNotEmpty;
  }

  Future<void> restoreSession(Map<String, dynamic> user) async {
    final session = await _authService.restoreSession(user);

    if (session == null) {
      _clearSession();
      return;
    }

    _applySession(session);

    if (_hasInternet == true) {
      connectToServer();
    }
  }

  Future<void> logout() async {
    _clearSession();
    await _authService.clearTokens();
  }

  Map<String, dynamic> get sessionData => {
    'id': _id,
    'name': _name,
    'email': _email,
  };

  void _clearSession() {
    _socketAuthRetryTimer?.cancel();
    _socketAuthRetryTimer = null;
    _token = '';
    _hasRefreshToken = false;
    _email = '';
    _name = '';
    _id = null;

    _socketService.disconnect();

    _messages.clear();
    _rooms.clear();

    _publishMessages();
    _publishRooms();
  }

  bool get isAuthenticated =>
      _id != null && (_token.isNotEmpty || _hasRefreshToken);

  void _scheduleSocketReconnectRetry() {
    if (_disposed ||
        !isAuthenticated ||
        _socketAuthRetryTimer?.isActive == true) {
      return;
    }
    _socketAuthRetryTimer = Timer(const Duration(seconds: 15), () {
      _socketAuthRetryTimer = null;
      if (!_disposed && isAuthenticated && !_socketService.isConnected) {
        connectToServer();
      }
    });
  }

  Future<void> _handleSocketAuthRejected(String rejectedToken) async {
    if (_disposed || _token != rejectedToken) return;
    final rejectedUserId = _id;

    final result = await _tryRefreshSession(failedToken: rejectedToken);
    if (rejectedUserId != _id) return;
    if (result.isSuccess && !_disposed && _token.isNotEmpty) {
      connectToServer();
    } else if (result.status == TokenRefreshStatus.unauthorized &&
        !_disposed &&
        _token == rejectedToken &&
        isAuthenticated) {
      // SocketService stops reconnecting after an authorization rejection.
      // Expire the session only when credentials are actually rejected.
      _expireSession();
    } else if (result.status == TokenRefreshStatus.transientFailure &&
        !_disposed &&
        isAuthenticated) {
      // Transient refresh failures should recover automatically rather than
      // leaving the foreground socket permanently disconnected.
      _scheduleSocketReconnectRetry();
    }
  }

  Future<TokenRefreshResult> _tryRefreshSession({String? failedToken}) async {
    if (_disposed) return const TokenRefreshResult.transientFailure();
    final userId = _id;
    final result = await _authService.refreshAccessTokenWithStatus(
      failedToken: failedToken ?? _token,
    );
    if (_disposed || userId != _id) {
      return const TokenRefreshResult.transientFailure();
    }
    if (result.isSuccess) {
      _token = result.accessToken!;
    }
    return result;
  }

  void _expireSession() {
    if (_disposed) return;
    final wasAuthenticated = isAuthenticated;
    unawaited(logout());
    if (wasAuthenticated && !_sessionExpiredController.isClosed) {
      _sessionExpiredController.add(null);
    }
  }

  Future<http.Response> _authorizedRequest(
    Future<http.Response> Function(String token) send,
  ) async {
    final requestUserId = _id;
    if (_token.isEmpty && _hasRefreshToken) {
      final result = await _tryRefreshSession(failedToken: '');
      if (result.isSuccess && requestUserId == _id) {
        connectToServer();
      } else if (result.status == TokenRefreshStatus.unauthorized &&
          requestUserId == _id) {
        _expireSession();
        return http.Response('Unauthorized', 401);
      } else {
        // Never dispatch an unauthenticated request with an empty token.
        return http.Response('{"message":"Unable to refresh session."}', 503);
      }
    }

    final initialToken = _token;
    var response = await send(initialToken);
    if (response.statusCode != 401 ||
        initialToken.isEmpty ||
        requestUserId != _id) {
      return response;
    }

    // Another concurrent request may have already refreshed _token in memory.
    if (_token.isNotEmpty && _token != initialToken) {
      response = await send(_token);
      if (response.statusCode != 401 || requestUserId != _id) {
        return response;
      }
    }

    final result = await _tryRefreshSession(failedToken: _token);
    if (result.isSuccess && requestUserId == _id) {
      connectToServer();
      response = await send(_token);
      if (response.statusCode == 401 && requestUserId == _id) {
        _expireSession();
      }
    } else if (result.status == TokenRefreshStatus.unauthorized &&
        requestUserId == _id) {
      _expireSession();
    }
    return response;
  }

  Future<http.Response> _authorizedGet(String path) =>
      _authorizedRequest((token) => _apiService.get(path, token: token));

  Future<http.Response> _authorizedPost(
    String path, {
    Map<String, dynamic>? body,
  }) => _authorizedRequest(
    (token) => _apiService.post(path, body: body, token: token),
  );

  Future<List<Map<String, dynamic>>> getUserRooms() async {
    final requestedUserId = _id;
    final http.Response response = await _authorizedGet('api/rooms');

    if (response.statusCode != 200) {
      throw Exception(
        'Loading rooms failed with status ${response.statusCode}.',
      );
    }

    final body = jsonDecode(response.body);

    if (body is! Map<String, dynamic> || body['rooms'] is! List) {
      throw const FormatException('The rooms response has an invalid format.');
    }

    final loadedRooms = (body['rooms'] as List)
        .whereType<Map<String, dynamic>>()
        .toList();
    if (requestedUserId == _id) {
      _rooms
        ..clear()
        ..addAll(loadedRooms);

      _publishRooms();
    }

    return loadedRooms;
  }

  String getUserName() {
    return _name;
  }

  int? getUser() {
    return _id;
  }

  Future<List<Map<String, dynamic>>> getUserContacts() async {
    final http.Response response = await _authorizedGet('api/contacts');

    if (response.statusCode != 200) {
      throw Exception(
        'Loading contacts failed with status ${response.statusCode}.',
      );
    }

    final body = jsonDecode(response.body);

    if (body is! Map<String, dynamic> || body['contacts'] is! List) {
      throw const FormatException(
        'The contacts response has an invalid format.',
      );
    }

    return (body['contacts'] as List)
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  Future<bool> userExist(String email) async {
    final http.Response response = await _authorizedPost(
      'api/user-exists',
      body: {'email': email},
    );

    if (response.statusCode == 200) return true;
    if (response.statusCode == 404) return false;

    throw Exception(
      'Checking user existence failed with status ${response.statusCode}.',
    );
  }

  Stream<List<Map<String, dynamic>>> get getRoomStream =>
      _roomController.stream;

  Future<int> createOrGetRoom(String email) async {
    final Map<String, dynamic> body = {'email': email};
    final http.Response response = await _authorizedPost(
      'api/create-or-get-room',
      body: body,
    );

    if (response.statusCode != 200 && response.statusCode != 201) return -1;

    final data = jsonDecode(response.body);

    if (data is Map<String, dynamic>) {
      final roomId = data['room_id'];

      if (roomId is int) return roomId > 0 ? roomId : -1;

      final parsedRoomId = int.tryParse(roomId?.toString() ?? '') ?? -1;
      return parsedRoomId > 0 ? parsedRoomId : -1;
    }

    return -1;
  }

  Future<bool> createContact(String name, String email) async {
    final Map<String, dynamic> data = {'name': name, 'email': email};
    final http.Response response = await _authorizedPost(
      'api/contact/create',
      body: data,
    );

    return response.statusCode == 200 || response.statusCode == 201;
  }

  Future<MessagePage> getMessagesPage(
    int roomId, {
    int limit = 50,
    int? beforeId,
  }) async {
    if (roomId <= 0) {
      throw ArgumentError.value(roomId, 'roomId', 'Must be a positive ID.');
    }
    final safeLimit = limit.clamp(1, 100);

    final queryParameters = <String, String>{'limit': safeLimit.toString()};

    if (beforeId != null && beforeId > 0) {
      queryParameters['before_id'] = beforeId.toString();
    }

    final query = Uri(queryParameters: queryParameters).query;

    final response = await _authorizedGet('api/rooms/$roomId/messages?$query');

    if (response.statusCode != 200) {
      throw Exception('Message request failed: ${response.statusCode}');
    }

    final body = jsonDecode(response.body);

    if (body is! Map<String, dynamic> || body['messages'] is! List) {
      throw const FormatException('Invalid message page response.');
    }

    final messages = (body['messages'] as List)
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    return MessagePage(messages: messages, hasMore: body['has_more'] == true);
  }

  List<Map<String, dynamic>> get currentMessages =>
      List<Map<String, dynamic>>.unmodifiable(_messages);

  Stream<List<Map<String, dynamic>>> get messageStream =>
      _messageController.stream;

  Stream<Map<String, dynamic>> get incomingMessageStream =>
      _incomingMessageController.stream;

  void _addMessage(Map<String, dynamic> message, {bool publish = true}) {
    if (!_incomingMessageController.isClosed) {
      _incomingMessageController.add(Map<String, dynamic>.from(message));
    }

    final activeRoomId = _socketService.activeRoomId;

    if (activeRoomId != null && _getMessageRoomId(message) != activeRoomId) {
      return;
    }

    final id = message['id']?.toString();

    if (id != null && _messages.any((item) => item['id']?.toString() == id)) {
      return;
    }

    _messages.add(message);

    if (publish) {
      _publishMessages();
    }
  }

  void _addRoom(Map<String, dynamic> room, {bool publish = true}) {
    if (!_incomingRoomController.isClosed) {
      _incomingRoomController.add(Map<String, dynamic>.from(room));
    }
    final roomId = room['id'] ?? room['room_id'] ?? room['roomId'];
    final normalizedRoom = roomId == null ? room : {...room, 'id': roomId};
    final id = roomId?.toString();
    if (id != null) {
      _rooms.removeWhere((item) => item['id']?.toString() == id);
    }
    _rooms.insert(0, normalizedRoom);
    if (publish) _publishRooms();
  }

  void _publishMessages() {
    _messageController.add(List<Map<String, dynamic>>.unmodifiable(_messages));
  }

  void _publishRooms() {
    _roomController.add(List<Map<String, dynamic>>.unmodifiable(_rooms));
  }

  int? _getMessageRoomId(Map<String, dynamic> message) {
    final roomId = message['room_id'] ?? message['room'] ?? message['roomId'];

    if (roomId is int) return roomId;

    return int.tryParse(roomId?.toString() ?? '');
  }

  void connectToServer() {
    if (_hasInternet == false) return;
    _socketAuthRetryTimer?.cancel();
    _socketAuthRetryTimer = null;
    if (_token.isEmpty) {
      if (_hasRefreshToken && !_disposed) {
        unawaited(() async {
          final result = await _tryRefreshSession(failedToken: '');
          if (result.isSuccess && !_disposed && _token.isNotEmpty) {
            _socketService.connect(baseUrl: _baseUrl, token: _token);
          } else if (result.status == TokenRefreshStatus.unauthorized) {
            _expireSession();
          } else if (result.status == TokenRefreshStatus.transientFailure) {
            _scheduleSocketReconnectRetry();
          }
        }());
      }
      return;
    }

    _socketService.connect(baseUrl: _baseUrl, token: _token);
  }

  void syncSocketRooms(Iterable<int> roomIds) {
    _socketService.syncJoinedRooms(roomIds);
  }

  /// Drops room subscriptions and transient data when a different account is
  /// selected on this client. A socket reconnect with the new token must not
  /// rejoin the previous account's active room.
  void resetForAccountSwitch() {
    _socketService.disconnect();
    _messages.clear();
    _rooms.clear();
    _publishMessages();
    _publishRooms();
    connectToServer();
  }

  void joinRoom(int roomId) {
    _messages.clear();
    _socketService.joinRoom(roomId);
  }

  void leaveRoom([int? roomId]) {
    if (roomId == null || _socketService.activeRoomId == roomId) {
      _messages.clear();
    }
    _socketService.leaveRoom(roomId);
  }

  Future<Map<String, dynamic>> sendMessageWithAck(
    int roomId,
    String text, {
    String? clientMessageId,
  }) async {
    final effectiveClientMessageId =
        clientMessageId ?? '${_id}_${DateTime.now().microsecondsSinceEpoch}';

    return _socketService.sendMessage(
      roomId: roomId,
      message: text,
      clientMessageId: effectiveClientMessageId,
    );
  }

  void dispose() {
    _disposed = true;
    _socketAuthRetryTimer?.cancel();
    _socketAuthRetryTimer = null;
    _internetSubscription?.cancel();

    _socketMessageSubscription.cancel();
    _socketRoomSubscription.cancel();
    _socketAuthRejectedSubscription.cancel();

    _socketService.dispose();
    _apiService.dispose();

    _internetStatusController.close();
    _sessionExpiredController.close();
    _messageController.close();
    _incomingMessageController.close();
    _incomingRoomController.close();
    _roomController.close();
  }
}
