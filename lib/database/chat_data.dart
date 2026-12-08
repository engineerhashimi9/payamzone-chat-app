import 'dart:collection';
import 'package:flutter/foundation.dart';
import './chat_store.dart';
import '../network.dart';
import '../utils/message_utils.dart';
import 'dart:async';
import 'dart:math';
import '../services/background_service.dart';

class ChatData extends ChangeNotifier {
  final ChatStore _database;
  final Network _network;
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _contacts = [];
  UnmodifiableListView<Map<String, dynamic>> _messagesView =
      UnmodifiableListView(const []);
  UnmodifiableListView<Map<String, dynamic>> _roomsView = UnmodifiableListView(
    const [],
  );
  UnmodifiableListView<Map<String, dynamic>> _contactsView =
      UnmodifiableListView(const []);
  Map<String, dynamic> _user = {};

  void _setMessages(List<Map<String, dynamic>> messages) {
    _messages = messages;
    _messagesView = UnmodifiableListView(_messages);
  }

  void _setRooms(List<Map<String, dynamic>> rooms) {
    _rooms = rooms;
    _roomsView = UnmodifiableListView(_rooms);
  }

  void _setContacts(List<Map<String, dynamic>> contacts) {
    _contacts = contacts;
    _contactsView = UnmodifiableListView(_contacts);
  }

  late final Future<void> _ready;
  late final StreamSubscription<bool> _internetStatusSubscription;
  late final StreamSubscription<bool> _socketStatusSubscription;
  late final StreamSubscription<Map<String, dynamic>> _messageSubscription;
  late final StreamSubscription<Map<String, dynamic>> _roomSubscription;
  late final StreamSubscription<void> _roomSyncSubscription;
  late final StreamSubscription<void> _sessionExpiredSubscription;
  Future<void> _incomingQueue = Future.value();
  Future<void>? _refreshRoomsInFlight;

  bool _disposed = false;
  bool _isFlushingMessages = false;
  bool _flushMessagesRequested = false;
  bool _isSyncingContacts = false;
  bool _contactSyncRequested = false;
  bool _sessionExpired = false;
  int? _activeRoomId;
  int _activeRoomGeneration = 0;
  int _sessionGeneration = 0;
  int _lastLocalId = 0;
  int _roomsMutationRevision = 0;
  final Set<int> _protectedRoomIdsDuringRefresh = {};

  int _nextLocalId() {
    final nowMicros = DateTime.now().toUtc().microsecondsSinceEpoch;
    _lastLocalId = min(-nowMicros, _lastLocalId - 1);
    return _lastLocalId;
  }

  void _recordRoomMutation(int roomId) {
    _roomsMutationRevision++;
    if (roomId > 0) {
      _protectedRoomIdsDuringRefresh.add(roomId);
    }
  }

  ChatData({ChatStore? database, Network? network})
    : _database = database ?? ChatDatabase.instance,
      _network = network ?? Network() {
    _ready = _loadDb();
    _messageSubscription = _network.incomingMessageStream.listen(
      _handleIncomingMessage,
    );
    _roomSubscription = _network.incomingRoomStream.listen(_handleIncomingRoom);
    _roomSyncSubscription = _network.roomSyncStream.listen((_) {
      unawaited(syncRoomsIfPossible());
    });
    _sessionExpiredSubscription = _network.sessionExpiredStream.listen((_) {
      unawaited(_handleSessionExpired());
    });

    // Listen for internet changes.
    _internetStatusSubscription = _network.internetStatusStream.listen((_) {
      if (_disposed) return;
      notifyListeners();
      if (_network.hasInternet == true && _network.isAuthenticated) {
        unawaited(syncContacts());
        unawaited(syncRoomsIfPossible());
      }
    });

    // Listen for socket changes.
    _socketStatusSubscription = _network.socketStatusStream.listen((connected) {
      if (_disposed) return;

      notifyListeners();

      if (connected) {
        _syncSocketJoinedRooms();
        unawaited(flushPendingMessages());
        unawaited(syncRoomsIfPossible());
      }
    });
  }
  bool? get hasInternet => _network.hasInternet;
  bool _hasMoreMessages = true;
  bool _isLoadingOlder = false;

  int? _oldestServerMessageId;

  bool get hasMoreMessages => _hasMoreMessages;

  bool get isLoadingOlder => _isLoadingOlder;

  bool get isSocketConnected => _network.isSocketConnected;
  bool get sessionExpired => _sessionExpired;
  Network get network => _network;
  int? get activeRoomId => _activeRoomId;

  void acknowledgeSessionExpired() {
    _sessionExpired = false;
  }

  Future<void> _handleSessionExpired() async {
    if (_disposed) return;
    await _ready;
    _sessionGeneration++;
    _activeRoomGeneration++;
    clearPendingNotificationRoomId();
    await stopBackgroundService();
    await _network.logout();
    await stopBackgroundService();
    await _database.logoutUser();
    _user = {};
    _setRooms([]);
    _setContacts([]);
    _setMessages([]);
    _activeRoomId = null;
    _oldestServerMessageId = null;
    _refreshRoomsInFlight = null;
    _protectedRoomIdsDuringRefresh.clear();
    _hasMoreMessages = true;
    _isLoadingOlder = false;
    _isFlushingMessages = false;
    _flushMessagesRequested = false;
    _isSyncingContacts = false;
    _contactSyncRequested = false;
    _sessionExpired = true;
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _loadDb() async {
    await _database.recoverSendingMessages();
    final userData = await _database.getUser();

    _user = Map<String, dynamic>.from(userData ?? {});

    if (_user.isNotEmpty) {
      await _network.restoreSession(_user);
      if (_network.isAuthenticated) {
        unawaited(startBackgroundService());
        // Remove old tokens only after migration succeeded.
        await _database.clearUserTokens();

        _user.remove('access_token');
        _user.remove('refresh_token');
      } else {
        // A profile without a restorable credential is a logged-out account.
        // Clear its private cached conversations instead of loading them into
        // an unauthenticated app session.
        await _database.logoutUser();
        _user = {};
      }
    }

    // Load contacts.
    final contactData = await _database.getContacts();

    _setContacts(
      contactData.map((contact) => Map<String, dynamic>.from(contact)).toList(),
    );

    // Load rooms.
    final roomData = await _database.getRooms();

    _setRooms(roomData.map((room) => Map<String, dynamic>.from(room)).toList());
    if (_network.isAuthenticated) {
      _syncSocketJoinedRooms();
    }

    if (!_disposed) {
      notifyListeners();
    }

    if (_network.hasInternet == true && _network.isAuthenticated) {
      unawaited(syncContacts());
      unawaited(syncRoomsIfPossible());
    }
  }

  Future<void> _saveAuthenticatedUser() async {
    final session = Map<String, dynamic>.from(_network.sessionData);

    final id = session['id'];

    if (id is! int) {
      throw StateError('Invalid user ID returned by the server.');
    }

    final existingId = _user['id'];

    if (existingId == null) {
      // First authenticated user on this device.
      await _database.insertUser(session);
    } else if (existingId == id) {
      // Same user logs in again.
      await _database.updateUser(session);
    } else {
      // A different account is logging in — clear previous user's cached data.
      _sessionGeneration++;
      clearPendingNotificationRoomId();
      await stopBackgroundService();
      _network.resetForAccountSwitch();
      await _database.logoutUser();
      _setRooms([]);
      _setContacts([]);
      _setMessages([]);
      _activeRoomId = null;
      _oldestServerMessageId = null;
      _refreshRoomsInFlight = null;
      _protectedRoomIdsDuringRefresh.clear();
      _isFlushingMessages = false;
      _flushMessagesRequested = false;
      _isSyncingContacts = false;
      _contactSyncRequested = false;
      await _database.insertUser(session);
      await restartBackgroundService();
    }

    _user = session;
  }

  UnmodifiableListView<Map<String, dynamic>> get contacts => _contactsView;
  UnmodifiableMapView<String, dynamic> get user => UnmodifiableMapView(_user);
  UnmodifiableListView<Map<String, dynamic>> get rooms => _roomsView;
  UnmodifiableListView<Map<String, dynamic>> get messages => _messagesView;
  Future<bool> login(String email, String password) async {
    await _ready;
    final success = await _network.loginUser(email, password);
    if (!success) return false;

    _sessionExpired = false;
    await _saveAuthenticatedUser();
    unawaited(startBackgroundService());

    notifyListeners();
    unawaited(syncContacts());

    return true;
  }

  Future<bool> register(String name, String email, String password) async {
    await _ready;

    final success = await _network.createUser(name, email, password);

    if (!success) return false;

    _sessionExpired = false;
    await _saveAuthenticatedUser();
    unawaited(startBackgroundService());

    notifyListeners();
    unawaited(syncContacts());

    return true;
  }

  int get messageCount => _messages.length;
  Map<String, dynamic> getByIndex(int index) {
    return _messages[index];
  }

  int get roomCount => _rooms.length;
  int get contactCount => _contacts.length;

  Future<void> addMessage(Map<String, dynamic> message) async {
    await _ready;
    final roomId = _parseId(
      message['room_id'] ?? message['room'] ?? message['roomId'],
    );
    final content =
        (message['content'] ?? message['message'] ?? message['text'])
            ?.toString();
    if (roomId == null || content == null || content.trim().isEmpty) {
      throw ArgumentError('A valid room and non-empty message are required.');
    }

    if (_parseId(
          message['id'] ?? message['message_id'] ?? message['server_id'],
        ) ==
        null) {
      await queueMessage(roomId, content);
      return;
    }

    final sessionGeneration = _sessionGeneration;
    final normalized = _normalizeMessage(message, fallbackRoomId: roomId);
    if (normalized == null) {
      throw ArgumentError('The message is missing required fields.');
    }
    _recordRoomMutation(roomId);
    await _database.upsertMessage(normalized);
    if (_disposed || sessionGeneration != _sessionGeneration) return;
    await _database.updateRoomLastMessage(
      roomId,
      normalized['content'].toString(),
      updatedAt: normalized['created_at']?.toString(),
    );
    if (_disposed || sessionGeneration != _sessionGeneration) return;
    await _refreshLocalRooms(sessionGeneration);
    if (_disposed || sessionGeneration != _sessionGeneration) return;
    if ((_activeRoomId ?? _network.activeRoomId) == roomId) {
      await _reloadActiveRoomMessages(roomId);
    } else if (!_disposed && sessionGeneration == _sessionGeneration) {
      notifyListeners();
    }
  }

  Future<void> addRoom(Map<String, dynamic> room) async {
    await cacheRoom(room);
  }

  Future<void> refreshRooms() {
    final existing = _refreshRoomsInFlight;
    if (existing != null) return existing;

    final future = _performRefreshRooms();
    _refreshRoomsInFlight = future;
    return future.whenComplete(() {
      if (identical(_refreshRoomsInFlight, future)) {
        _refreshRoomsInFlight = null;
      }
    });
  }

  Future<void> _performRefreshRooms() async {
    await _ready;
    if (_disposed || !_network.isAuthenticated) return;
    final sessionGeneration = _sessionGeneration;
    final userId = _network.getUser();
    final startMutationRevision = _roomsMutationRevision;
    _protectedRoomIdsDuringRefresh.clear();

    // 1. Get rooms from server.
    final remoteRooms = await _network.getUserRooms();
    if (_disposed ||
        sessionGeneration != _sessionGeneration ||
        userId != _network.getUser()) {
      return;
    }

    // 2. Save or update all rooms in a single SQLite transaction, pruning
    // rooms deleted on the server while protecting the currently open room and
    // any rooms mutated locally while this request was in flight.
    final protectedIds = <int>{};
    if (_activeRoomId != null) protectedIds.add(_activeRoomId!);
    if (_network.activeRoomId != null) protectedIds.add(_network.activeRoomId!);
    if (startMutationRevision != _roomsMutationRevision) {
      protectedIds.addAll(_protectedRoomIdsDuringRefresh);
    }
    await _database.upsertRooms(
      remoteRooms,
      pruneMissing: true,
      protectedRoomIds: protectedIds,
    );

    // 3. Read the updated local database.
    final localRooms = await _database.getRooms();
    if (sessionGeneration != _sessionGeneration ||
        userId != _network.getUser()) {
      return;
    }
    final updatedRooms = localRooms
        .map((room) => Map<String, dynamic>.from(room))
        .toList();

    if (!_disposed && !_roomsEqual(_rooms, updatedRooms)) {
      _setRooms(updatedRooms);
      _syncSocketJoinedRooms();
      notifyListeners();
    } else if (!_disposed) {
      _syncSocketJoinedRooms();
    }
  }

  Future<void> syncRoomsIfPossible() async {
    try {
      await _ready;
      if (_disposed ||
          !_network.isAuthenticated ||
          _network.hasInternet == false) {
        return;
      }
      await refreshRooms();
    } catch (error) {
      debugPrint('Background room sync failed: $error');
    }
  }

  void _handleIncomingRoom(Map<String, dynamic> raw) {
    unawaited(_persistIncomingRoom(raw, _sessionGeneration));
  }

  Future<void> _persistIncomingRoom(
    Map<String, dynamic> raw,
    int sessionGeneration,
  ) async {
    try {
      await _ready;
      if (_disposed || sessionGeneration != _sessionGeneration) return;

      final id = _parseId(raw['id'] ?? raw['room_id'] ?? raw['roomId']);
      final name = raw['name']?.toString().trim();

      if (id != null && name != null && name.isNotEmpty) {
        _recordRoomMutation(id);
        await _database.upsertRoom({...raw, 'id': id, 'name': name});
        if (_disposed || sessionGeneration != _sessionGeneration) return;
        await _refreshLocalRooms(sessionGeneration);
        if (!_disposed && sessionGeneration == _sessionGeneration) {
          notifyListeners();
        }
      }

      await syncRoomsIfPossible();
    } catch (error) {
      debugPrint('Persisting incoming room failed: $error');
    }
  }

  bool _roomsEqual(
    List<Map<String, dynamic>> first,
    List<Map<String, dynamic>> second,
  ) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      final a = first[i];
      final b = second[i];
      if (a['id'] != b['id'] ||
          a['name'] != b['name'] ||
          a['last_message'] != b['last_message'] ||
          a['is_group'] != b['is_group'] ||
          a['updated_at'] != b['updated_at']) {
        return false;
      }
    }
    return true;
  }

  Future<void> addContact(Map<String, dynamic> contact) async {
    final sessionGeneration = _sessionGeneration;
    await _ready;
    if (_disposed || sessionGeneration != _sessionGeneration) return;

    final name = contact['name']?.toString().trim() ?? '';
    final email = contact['email']?.toString().trim() ?? '';
    if (name.isEmpty || email.isEmpty) {
      throw ArgumentError('Contact name and email are required.');
    }

    final existing = await _database.getContactByEmail(email);
    if (_disposed || sessionGeneration != _sessionGeneration) return;
    final id = _parseId(existing?['id']) ?? _nextLocalId();
    final localContact = <String, dynamic>{
      'id': id,
      'name': name,
      'email': email,
      'is_contact': contact['is_contact'] ?? 0,
      'sync_status': 'pending',
      'created_at':
          contact['created_at'] ?? DateTime.now().toUtc().toIso8601String(),
    };

    if (existing == null) {
      await _database.insertContact(localContact);
    } else {
      await _database.updateContact(localContact);
    }
    if (_disposed || sessionGeneration != _sessionGeneration) return;

    final localContacts = await _database.getContacts();
    if (_disposed || sessionGeneration != _sessionGeneration) return;
    _setContacts(
      localContacts.map((item) => Map<String, dynamic>.from(item)).toList(),
    );
    notifyListeners();

    unawaited(syncContacts());
  }

  Future<void> syncContacts({bool rethrowOnError = false}) async {
    await _ready;
    if (_disposed ||
        !_network.isAuthenticated ||
        _network.hasInternet != true) {
      return;
    }
    if (_isSyncingContacts) {
      _contactSyncRequested = true;
      return;
    }

    final sessionGeneration = _sessionGeneration;
    _isSyncingContacts = true;
    try {
      do {
        _contactSyncRequested = false;
        await _syncContactsOnce(rethrowRefreshError: rethrowOnError);
      } while (_contactSyncRequested &&
          !_disposed &&
          sessionGeneration == _sessionGeneration &&
          _network.isAuthenticated &&
          _network.hasInternet == true);
    } finally {
      if (sessionGeneration == _sessionGeneration) {
        _isSyncingContacts = false;
      }
    }
  }

  Future<void> _syncContactsOnce({bool rethrowRefreshError = false}) async {
    try {
      final sessionGeneration = _sessionGeneration;
      final userId = _network.getUser();
      final pendingContacts = await _database.getPendingContacts();
      for (final contact in pendingContacts) {
        if (_disposed ||
            sessionGeneration != _sessionGeneration ||
            userId != _network.getUser() ||
            _network.hasInternet != true) {
          break;
        }

        final name = contact['name']?.toString().trim() ?? '';
        final email = contact['email']?.toString().trim() ?? '';
        if (name.isEmpty || email.isEmpty) {
          debugPrint('Skipping local contact with missing name or email.');
          continue;
        }

        try {
          final created = await _network.createContact(name, email);
          if (created &&
              sessionGeneration == _sessionGeneration &&
              userId == _network.getUser()) {
            await _database.markContactSynced(email);
          }
        } catch (error) {
          debugPrint('Contact synchronization failed for $email: $error');
        }
      }

      if (!_disposed &&
          sessionGeneration == _sessionGeneration &&
          userId == _network.getUser() &&
          _network.hasInternet == true) {
        await refreshContacts();
      }
    } catch (error) {
      debugPrint('Contact synchronization failed: $error');
      if (rethrowRefreshError) rethrow;
    }
  }

  Future<void> refreshContacts() async {
    await _ready;
    if (_disposed || !_network.isAuthenticated) return;
    final sessionGeneration = _sessionGeneration;
    final userId = _network.getUser();

    // 1. Fetch contacts from server.
    final remoteContacts = await _network.getUserContacts();
    if (_disposed ||
        sessionGeneration != _sessionGeneration ||
        userId != _network.getUser()) {
      return;
    }

    // 2. Save or update synced contacts and prune deletions in one transaction.
    await _database.upsertContacts(remoteContacts, pruneMissing: true);
    if (_disposed || sessionGeneration != _sessionGeneration) return;

    // 3. Read SQLite.
    final localContacts = await _database.getContacts();
    if (sessionGeneration != _sessionGeneration ||
        userId != _network.getUser()) {
      return;
    }

    // 4. Update Provider.
    _setContacts(
      localContacts
          .map((contact) => Map<String, dynamic>.from(contact))
          .toList(),
    );

    notifyListeners();
  }

  Future<bool> userLoggedIn() async {
    await _ready;

    return _network.isAuthenticated;
  }

  Future<void> insertUser(Map<String, dynamic> user) async {
    await _ready;
    final id = await _database.insertUser(user);
    _user = {
      "id": id,
      "name": user["name"],
      "email": user["email"],
      "refresh_token": user["refresh_token"],
      "access_token": user["access_token"],
      "created_at": user["created_at"],
    };
    notifyListeners();
  }

  Future<void> updateUser(Map<String, dynamic> user) async {
    await _ready;
    final id = await _database.updateUser(user);
    _user = {
      "id": id,
      "name": user["name"],
      "email": user["email"],
      "created_at": user["created_at"],
    };
    notifyListeners();
  }

  Future<void> logout() async {
    await _ready;
    _sessionGeneration++;
    _activeRoomGeneration++;

    // Clear secure tokens and disconnect Socket.IO.
    _sessionGeneration++;
    _activeRoomGeneration++;
    clearPendingNotificationRoomId();

    await stopBackgroundService();
    await _network.logout();
    // A service start may have been in flight when logout began. Stop again
    // after secure tokens are cleared so it cannot remain active on old creds.
    await stopBackgroundService();

    // Remove saved user profile and cached data.
    await _database.logoutUser();

    _user = {};
    _setRooms([]);
    _setContacts([]);
    _setMessages([]);
    _activeRoomId = null;
    _oldestServerMessageId = null;
    _refreshRoomsInFlight = null;
    _protectedRoomIdsDuringRefresh.clear();
    _hasMoreMessages = true;
    _isLoadingOlder = false;
    _sessionExpired = false;
    _isFlushingMessages = false;
    _flushMessagesRequested = false;
    _isSyncingContacts = false;
    _contactSyncRequested = false;

    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> updateContact(Map<String, dynamic> contact) async {
    await _ready;
    final id = await _database.updateContact(contact);
    final index = _contacts.indexWhere((c) => c["id"] == id);
    if (index != -1) {
      final updated = List<Map<String, dynamic>>.from(_contacts);
      updated[index] = {...updated[index], ...contact, 'id': id};
      _setContacts(updated);
      notifyListeners();
    }
  }

  Future<void> updateRoom(Map<String, dynamic> room) async {
    await _ready;
    final id = await _database.updateRoom(room);
    final index = _rooms.indexWhere((r) => r["id"] == id);
    if (index != -1) {
      final updated = List<Map<String, dynamic>>.from(_rooms);
      updated[index] = {...updated[index], ...room, 'id': id};
      _setRooms(updated);
      notifyListeners();
    }
  }

  int? _parseId(dynamic value) {
    if (value is int) return value;

    return int.tryParse(value?.toString() ?? '');
  }

  void enterRoom(int roomId) {
    if (_activeRoomId != roomId) {
      _activeRoomGeneration++;
      _setMessages([]);
    }
    _activeRoomId = roomId;
    _hasMoreMessages = true;
    _isLoadingOlder = false;
    _oldestServerMessageId = null;
    _network.joinRoom(roomId);
  }

  void leaveRoom(int roomId) {
    if (_activeRoomId == roomId) {
      _activeRoomGeneration++;
      _activeRoomId = null;
      _setMessages([]);
      _oldestServerMessageId = null;
      _hasMoreMessages = true;
      _isLoadingOlder = false;
    }
    _network.leaveRoom(roomId);
  }

  Map<String, dynamic>? _normalizeMessage(
    Map<String, dynamic> raw, {
    required int fallbackRoomId,
  }) {
    final id = _parseId(raw['id'] ?? raw['message_id'] ?? raw['server_id']);

    final roomId =
        _parseId(raw['room_id'] ?? raw['room'] ?? raw['roomId']) ??
        fallbackRoomId;

    final content = (raw['content'] ?? raw['message'] ?? raw['text'])
        ?.toString();

    if (id == null || content == null) {
      debugPrint('Skipping message: missing server ID or content.');
      return null;
    }

    final rawClientId =
        (raw['client_message_id'] ?? raw['clientMessageId'] ?? raw['client_id'])
            ?.toString()
            .trim();
    final clientMessageId = (rawClientId == null || rawClientId.isEmpty)
        ? null
        : rawClientId;

    return {
      'id': id,
      'room_id': roomId,
      'author_id': _parseId(
        raw['author_id'] ?? raw['sender_id'] ?? raw['user_id'],
      ),
      'author': (raw['author'] ?? raw['sender'] ?? 'Unknown').toString(),
      'content': content,
      'created_at': normalizeTimestampString(raw['created_at']),
      'client_message_id': clientMessageId,
      'delivery_status': 'sent',
    };
  }

  Map<String, dynamic> _toUiMessage(Map<String, dynamic> row) {
    return {...row, 'message': row['content']};
  }

  void _handleIncomingMessage(Map<String, dynamic> raw) {
    final sessionGeneration = _sessionGeneration;
    _incomingQueue = _incomingQueue.then(
      (_) => _persistIncomingMessage(raw, sessionGeneration),
    );
  }

  Future<void> _persistIncomingMessage(
    Map<String, dynamic> raw,
    int sessionGeneration,
  ) async {
    try {
      await _ready;
      if (_disposed || sessionGeneration != _sessionGeneration) return;

      final fallbackRoomId = _activeRoomId ?? _network.activeRoomId;
      final parsedRoomId = _parseId(
        raw['room_id'] ?? raw['room'] ?? raw['roomId'],
      );
      final targetRoomId = parsedRoomId ?? fallbackRoomId;
      if (targetRoomId == null) return;

      final message = _normalizeMessage(raw, fallbackRoomId: targetRoomId);
      if (message == null) return;

      final existingRoomIndex = _rooms.indexWhere(
        (room) => _parseId(room['id']) == targetRoomId,
      );
      final needsRoomSync =
          existingRoomIndex == -1 ||
          _rooms[existingRoomIndex]['name']?.toString() ==
              'Chat #$targetRoomId';

      _recordRoomMutation(targetRoomId);
      await _database.upsertMessage(message);
      if (_disposed || sessionGeneration != _sessionGeneration) return;
      await _database.updateRoomLastMessage(
        targetRoomId,
        message['content'].toString(),
        updatedAt: message['created_at']?.toString(),
      );
      if (_disposed || sessionGeneration != _sessionGeneration) return;
      await _refreshLocalRooms(sessionGeneration);
      if (_disposed || sessionGeneration != _sessionGeneration) return;

      final activeRoom = _activeRoomId ?? _network.activeRoomId;
      if (activeRoom == targetRoomId) {
        final localMessages = await _database.getMessages(targetRoomId);
        if (_disposed || sessionGeneration != _sessionGeneration) return;
        _updateOldestMessageCursor(targetRoomId, localMessages);
        _setMessages(localMessages.map(_toUiMessage).toList());
      }

      if (!_disposed && sessionGeneration == _sessionGeneration) {
        notifyListeners();
      }

      if (needsRoomSync) {
        unawaited(syncRoomsIfPossible());
      }
    } catch (error) {
      debugPrint('Persisting incoming message failed: $error');
    }
  }

  void _syncSocketJoinedRooms() {
    if (_disposed || !_network.isAuthenticated) return;
    _network.syncSocketRooms(
      _rooms.map((room) => _parseId(room['id'])).whereType<int>(),
    );
  }

  Future<void> _refreshLocalRooms(int sessionGeneration) async {
    final localRooms = await _database.getRooms();
    if (_disposed || sessionGeneration != _sessionGeneration) return;
    _setRooms(
      localRooms.map((room) => Map<String, dynamic>.from(room)).toList(),
    );
    _syncSocketJoinedRooms();
  }

  List<Map<String, dynamic>> _prepareServerMessageBatch(
    List<Map<String, dynamic>> rawMessages,
    int roomId,
  ) {
    final batch = <Map<String, dynamic>>[];
    for (final raw in rawMessages) {
      final normalized = _normalizeMessage(raw, fallbackRoomId: roomId);
      if (normalized == null) continue;
      batch.add({...normalized, 'delivery_status': 'sent', 'last_error': null});
    }
    return batch;
  }

  Future<void> loadCachedMessages(int roomId) async {
    final sessionGeneration = _sessionGeneration;
    await _ready;

    final localMessages = await _database.getMessages(roomId);
    if (_disposed || sessionGeneration != _sessionGeneration) return;

    if ((_activeRoomId ?? _network.activeRoomId) != roomId &&
        _activeRoomId != null) {
      return;
    }

    _updateOldestMessageCursor(roomId, localMessages);

    _setMessages(localMessages.map(_toUiMessage).toList());

    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<List<Map<String, dynamic>>> _syncMessagePage(
    int roomId, {
    int? beforeId,
  }) async {
    await _ready;
    final sessionGeneration = _sessionGeneration;
    final userId = _network.getUser();
    final page = await _network.getMessagesPage(
      roomId,
      limit: 50,
      beforeId: beforeId,
    );

    if (_disposed ||
        sessionGeneration != _sessionGeneration ||
        userId != _network.getUser()) {
      return const [];
    }

    final batch = _prepareServerMessageBatch(page.messages, roomId);
    await _database.upsertMessages(batch);

    final localMessages = await _database.getMessages(roomId);
    // Pagination state belongs to the visible room. A request for a room that
    // was left while the request was in flight must not reset the new room's
    // cursor or `hasMore` flag.
    if ((_activeRoomId ?? _network.activeRoomId) == roomId) {
      _updateOldestMessageCursor(roomId, localMessages);
      _hasMoreMessages = page.hasMore;
    }

    return localMessages;
  }

  Future<void> syncMessages(int roomId) async {
    final sessionGeneration = _sessionGeneration;
    await _ready;

    final localMessages = await _syncMessagePage(roomId);
    if (_disposed || sessionGeneration != _sessionGeneration) return;

    if (localMessages.isNotEmpty) {
      final latest = localMessages.last;
      final latestContent = latest['content']?.toString();
      if (latestContent != null && latestContent.isNotEmpty) {
        await _database.updateRoomLastMessage(
          roomId,
          latestContent,
          updatedAt: latest['created_at']?.toString(),
        );
        if (_disposed || sessionGeneration != _sessionGeneration) return;
        await _refreshLocalRooms(sessionGeneration);
      }
    }

    final currentActive = _activeRoomId ?? _network.activeRoomId;
    if (currentActive != roomId) return;

    _setMessages(localMessages.map(_toUiMessage).toList());

    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> loadOlderMessages(int roomId) async {
    if (_isLoadingOlder ||
        !_hasMoreMessages ||
        _oldestServerMessageId == null) {
      return;
    }

    final sessionGeneration = _sessionGeneration;
    final roomGeneration = _activeRoomGeneration;
    _isLoadingOlder = true;

    if (!_disposed) {
      notifyListeners();
    }

    try {
      final localMessages = await _syncMessagePage(
        roomId,
        beforeId: _oldestServerMessageId,
      );

      if (_disposed ||
          sessionGeneration != _sessionGeneration ||
          roomGeneration != _activeRoomGeneration ||
          (_activeRoomId ?? _network.activeRoomId) != roomId) {
        return;
      }

      _setMessages(localMessages.map(_toUiMessage).toList());
    } catch (error) {
      debugPrint('Loading older messages failed: $error');

      rethrow;
    } finally {
      if (roomGeneration == _activeRoomGeneration) {
        _isLoadingOlder = false;
      }

      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  Future<void> cacheRoom(Map<String, dynamic> room) async {
    final sessionGeneration = _sessionGeneration;
    await _ready;
    if (_disposed || sessionGeneration != _sessionGeneration) return;

    final roomId = parseIntId(room['id']);
    if (roomId != null) {
      _recordRoomMutation(roomId);
    }
    await _database.upsertRoom(room);
    if (_disposed || sessionGeneration != _sessionGeneration) return;

    await _refreshLocalRooms(sessionGeneration);

    if (!_disposed && sessionGeneration == _sessionGeneration) {
      notifyListeners();
    }
  }

  Future<void> queueMessage(int roomId, String content) async {
    final sessionGeneration = _sessionGeneration;
    await _ready;
    if (_disposed || sessionGeneration != _sessionGeneration) {
      throw StateError('Your session changed before the message was saved.');
    }

    final text = content.trim();

    if (text.isEmpty) {
      throw ArgumentError('Message cannot be empty.');
    }

    final userId = _network.getUser();

    if (userId == null) {
      throw StateError('You must be authenticated to send messages.');
    }
    if (roomId <= 0) {
      throw ArgumentError.value(roomId, 'roomId', 'Must be a positive ID.');
    }

    final now = DateTime.now().toUtc();
    final timestamp = now.microsecondsSinceEpoch;

    final clientMessageId =
        '${userId}_${timestamp}_${Random.secure().nextInt(1 << 32)}';

    final localId = _nextLocalId();
    final senderName = _network.getUserName().trim().isNotEmpty
        ? _network.getUserName().trim()
        : (_user['name']?.toString().trim().isNotEmpty == true
              ? _user['name'].toString().trim()
              : 'Me');

    final queuedMessage = <String, dynamic>{
      'id': localId,
      'room_id': roomId,
      'author_id': userId,
      'author': senderName,
      'content': text,
      'client_message_id': clientMessageId,
      'delivery_status': 'pending',
      'retry_count': 0,
      'last_error': null,
      'created_at': now.toIso8601String(),
    };

    // Save before attempting network delivery.
    _recordRoomMutation(roomId);
    await _database.upsertMessage(queuedMessage);
    if (_disposed || sessionGeneration != _sessionGeneration) return;
    await _database.updateRoomLastMessage(
      roomId,
      text,
      updatedAt: queuedMessage['created_at']?.toString(),
    );
    if (_disposed || sessionGeneration != _sessionGeneration) return;
    await _refreshLocalRooms(sessionGeneration);

    if (_disposed || sessionGeneration != _sessionGeneration) return;
    await _reloadActiveRoomMessages(roomId);

    // Start delivery only when Socket.IO is connected.
    if (_network.isSocketConnected) {
      unawaited(flushPendingMessages());
    }
  }

  Future<void> _reloadActiveRoomMessages(int roomId) async {
    final sessionGeneration = _sessionGeneration;
    final currentActive = _activeRoomId ?? _network.activeRoomId;
    if (currentActive != roomId) return;

    final rows = await _database.getMessages(roomId);

    if (_disposed || sessionGeneration != _sessionGeneration) return;

    _setMessages(rows.map(_toUiMessage).toList());

    notifyListeners();
  }

  Future<void> flushPendingMessages() async {
    if (_disposed || !_network.isSocketConnected) {
      return;
    }
    if (_isFlushingMessages) {
      _flushMessagesRequested = true;
      return;
    }

    _isFlushingMessages = true;
    final sessionGeneration = _sessionGeneration;
    final userId = _network.getUser();

    try {
      await _ready;

      do {
        _flushMessagesRequested = false;
        final pendingMessages = await _database.getPendingMessages();

        for (final localMessage in pendingMessages) {
          if (_disposed ||
              sessionGeneration != _sessionGeneration ||
              userId != _network.getUser() ||
              !_network.isSocketConnected) {
            break;
          }

          final clientMessageId = localMessage['client_message_id']?.toString();
          final roomId = _parseId(localMessage['room_id']);
          final content = localMessage['content']?.toString();

          if (clientMessageId == null ||
              roomId == null ||
              content == null ||
              content.trim().isEmpty) {
            continue;
          }

          // Set status to sending and increment attempts.
          final marked = await _database.markMessageSending(clientMessageId);
          if (marked == 0) continue;

          await _reloadActiveRoomMessages(roomId);

          final response = await _network.sendMessageWithAck(
            roomId,
            content,
            clientMessageId: clientMessageId,
          );

          if (_disposed ||
              sessionGeneration != _sessionGeneration ||
              userId != _network.getUser()) {
            break;
          }

          final responseStatus = response['status']?.toString();
          final success = responseStatus == 'ok' || responseStatus == 'success';

          if (success) {
            final rawResponse = response['message'];
            final ackMessage = rawResponse is Map
                ? Map<String, dynamic>.from(rawResponse)
                : response;

            final normalized = _normalizeMessage(
              ackMessage,
              fallbackRoomId: roomId,
            );

            if (normalized != null &&
                normalized['id'] is int &&
                normalized['id'] as int > 0) {
              await _database.upsertMessage({
                ...normalized,
                'client_message_id': clientMessageId,
                'delivery_status': 'sent',
                'last_error': null,
              });
            } else {
              await _database.updateMessageDelivery(
                clientMessageId,
                'sent',
                error: null,
              );
            }
          } else {
            final reason = response['reason']?.toString();

            final transientFailure = {
              'timeout',
              'not_connected',
              'connection_error',
            }.contains(reason);

            await _database.updateMessageDelivery(
              clientMessageId,
              transientFailure ? 'pending' : 'failed',
              error: reason ?? 'Message delivery failed.',
            );
          }

          await _reloadActiveRoomMessages(roomId);
        }
      } while (_flushMessagesRequested &&
          !_disposed &&
          sessionGeneration == _sessionGeneration &&
          userId == _network.getUser() &&
          _network.isSocketConnected);
    } catch (error) {
      debugPrint('Offline queue processing failed: $error');
    } finally {
      if (sessionGeneration == _sessionGeneration) {
        _isFlushingMessages = false;
      }
    }
  }

  Future<void> retryMessage(String clientMessageId) async {
    final sessionGeneration = _sessionGeneration;
    await _ready;
    if (_disposed || sessionGeneration != _sessionGeneration) return;

    await _database.updateMessageDelivery(clientMessageId, 'pending');
    if (_disposed || sessionGeneration != _sessionGeneration) return;

    final activeRoom = _activeRoomId ?? _network.activeRoomId;
    if (activeRoom != null) {
      await _reloadActiveRoomMessages(activeRoom);
    }

    await flushPendingMessages();
  }

  void _updateOldestMessageCursor(
    int roomId,
    List<Map<String, dynamic>> messages,
  ) {
    if ((_activeRoomId ?? _network.activeRoomId) != roomId) return;

    final serverIds = messages
        .map((message) => _parseId(message['id']))
        .whereType<int>()
        .where((id) => id > 0)
        .toList();

    if (serverIds.isEmpty) {
      _oldestServerMessageId = null;
      return;
    }

    serverIds.sort();

    _oldestServerMessageId = serverIds.first;
  }

  @override
  void dispose() {
    _disposed = true;
    _internetStatusSubscription.cancel();
    _socketStatusSubscription.cancel();
    _messageSubscription.cancel();
    _roomSubscription.cancel();
    _roomSyncSubscription.cancel();
    _sessionExpiredSubscription.cancel();
    _network.dispose();

    super.dispose();
  }
}
