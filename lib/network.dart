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
  final List<Map<String, dynamic>> _contacts = [];
  late AuthService _authService;

  final InternetConnection _internetChecker = InternetConnection();

  StreamSubscription<InternetStatus>? _internetSubscription;
  final _internetStatusController = StreamController<bool>.broadcast();
  final _sessionExpiredController = StreamController<void>.broadcast();
  bool? _hasInternet;
  bool _disposed = false;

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
      _,
    ) {
      unawaited(_handleSocketAuthRejected());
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

    if (connected && _token.isNotEmpty) {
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

  // static const String _baseUrl = String.fromEnvironment(
  //   'API_BASE_URL',
  //   defaultValue: 'https://chat-app-server-l77o.onrender.com/',
  // );
  static const String _baseUrl = "https://chat-app-server-l77o.onrender.com";
  // static const String _baseUrl = "http://localhost:5000/";
  // static const String _baseUrl = "http://10.0.2";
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

  void logout() {
    _clearSession();
    _authService.clearTokens();
  }

  Map<String, dynamic> get sessionData => {
    'id': _id,
    'name': _name,
    'email': _email,
  };

  void _clearSession() {
    _token = '';
    _email = '';
    _name = '';
    _id = null;

    _socketService.disconnect();

    _messages.clear();
    _rooms.clear();
    _contacts.clear();

    _publishMessages();
    _publishRooms();
  }

  bool get isAuthenticated => _id != null && _token.isNotEmpty;

  Future<void> _handleSocketAuthRejected() async {
    if (_disposed || _token.isEmpty) return;

    final refreshed = await _tryRefreshSession();
    if (refreshed && !_disposed && _token.isNotEmpty) {
      connectToServer();
    }
  }

  Future<bool> _tryRefreshSession() async {
    if (_disposed) return false;
    final newToken = await _authService.refreshAccessToken();
    if (_disposed || newToken == null || newToken.isEmpty) {
      return false;
    }
    _token = newToken;
    return true;
  }

  void _expireSession() {
    if (_disposed) return;
    final wasAuthenticated = isAuthenticated;
    logout();
    if (wasAuthenticated && !_sessionExpiredController.isClosed) {
      _sessionExpiredController.add(null);
    }
  }

  Future<http.Response> _authorizedGet(String path) async {
    var response = await _apiService.get(path, token: _token);
    if (response.statusCode == 401 && _token.isNotEmpty) {
      final refreshed = await _tryRefreshSession();
      if (refreshed) {
        connectToServer();
        response = await _apiService.get(path, token: _token);
      }
      if (response.statusCode == 401) {
        _expireSession();
      }
    }
    return response;
  }

  Future<http.Response> _authorizedPost(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    var response = await _apiService.post(path, body: body, token: _token);
    if (response.statusCode == 401 && _token.isNotEmpty) {
      final refreshed = await _tryRefreshSession();
      if (refreshed) {
        connectToServer();
        response = await _apiService.post(path, body: body, token: _token);
      }
      if (response.statusCode == 401) {
        _expireSession();
      }
    }
    return response;
  }

  Future<List<Map<String, dynamic>>> getUserRooms() async {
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
    _rooms
      ..clear()
      ..addAll(loadedRooms);

    _publishRooms();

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

    return response.statusCode == 200;
  }

  Stream<List<Map<String, dynamic>>> get getRoomStream =>
      _roomController.stream;

  Future<int> createOrGetRoom(String email) async {
    final Map<String, dynamic> body = {'email': email};
    final http.Response response = await _authorizedPost(
      'api/create-or-get-room',
      body: body,
    );

    if (response.statusCode != 200) return -1;

    final data = jsonDecode(response.body);

    if (data is Map<String, dynamic>) {
      final roomId = data['room_id'];

      if (roomId is int) return roomId;

      return int.tryParse(roomId?.toString() ?? '') ?? -1;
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

    final id = message['id'];

    if (id != null && _messages.any((item) => item['id'] == id)) {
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
    final id = room['id'];
    if (id != null) {
      _rooms.removeWhere((item) => item['id'] == id);
    }
    _rooms.insert(0, room);
    if (publish) _publishRooms();
  }

  void _publishMessages() {
    _messageController.add(List<Map<String, dynamic>>.unmodifiable(_messages));
  }

  void _publishRooms() {
    _roomController.add(List<Map<String, dynamic>>.unmodifiable(_rooms));
  }

  int? _getMessageRoomId(Map<String, dynamic> message) {
    final roomId = message['room_id'];

    if (roomId is int) return roomId;

    return int.tryParse(roomId?.toString() ?? '');
  }

  void connectToServer() {
    if (_token.isEmpty || _hasInternet == false) return;

    _socketService.connect(baseUrl: _baseUrl, token: _token);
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

    final response = await _socketService.sendMessage(
      roomId: roomId,
      message: text,
      clientMessageId: effectiveClientMessageId,
    );

    if (response['status'] == 'ok') {
      final rawMessage = response['message'];

      if (rawMessage is Map) {
        _addMessage(Map<String, dynamic>.from(rawMessage));
      }
    }

    return response;
  }

  void dispose() {
    _disposed = true;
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
