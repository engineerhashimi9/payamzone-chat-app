import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as io;

import 'socket_service.dart';

// Keep this URL identical to Network's API_BASE_URL.
const String _apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://chat-app-server-l77o.onrender.com',
);

const String _messageChannelId = 'payamzone_messages';
const int _foregroundServiceNotificationId = 441;
const int _maxTrackedNotificationIds = 200;

const AndroidNotificationChannel _messageChannel = AndroidNotificationChannel(
  _messageChannelId,
  'Messages',
  description: 'Notifications for incoming Payamzone messages.',
  importance: Importance.high,
);

const List<String> _backgroundRoomEvents = [
  'room_added',
  'new_room',
  'room_created',
  'added_to_room',
  'room_updated',
  'rooms_updated',
];

bool _backgroundServiceInitialized = false;
bool _lastKnownForeground = false;
bool _desiredRunning = false;
int _controlGeneration = 0;
Future<void> _controlQueue = Future.value();
StreamSubscription<Map<String, dynamic>?>? _visibilityRequestSubscription;
bool Function(int roomId)? _notificationTapHandler;
int? _pendingNotificationRoomId;

bool get hasPendingNotificationRoom => _pendingNotificationRoomId != null;

void setNotificationTapHandler(bool Function(int roomId)? handler) {
  _notificationTapHandler = handler;
  if (handler != null && _pendingNotificationRoomId != null) {
    final pendingRoomId = _pendingNotificationRoomId!;
    if (handler(pendingRoomId)) {
      if (_pendingNotificationRoomId == pendingRoomId) {
        _pendingNotificationRoomId = null;
      }
    }
  }
}

int? takePendingNotificationRoomId() {
  final roomId = _pendingNotificationRoomId;
  _pendingNotificationRoomId = null;
  return roomId;
}

void clearPendingNotificationRoomId() {
  _pendingNotificationRoomId = null;
}

void _handleNotificationPayload(String? payload) {
  final roomId = _parseId(payload);
  if (roomId == null || roomId <= 0) return;

  final handler = _notificationTapHandler;
  if (handler != null && handler(roomId)) {
    return;
  }
  _pendingNotificationRoomId = roomId;
}

enum _BackgroundRefreshStatus { updated, unauthorized, transientFailure }

class _BackgroundRefreshResult {
  final _BackgroundRefreshStatus status;
  final String? token;
  final int? userId;

  const _BackgroundRefreshResult._({
    required this.status,
    this.token,
    this.userId,
  });

  const _BackgroundRefreshResult.updated(String token, {int? userId})
    : this._(
        status: _BackgroundRefreshStatus.updated,
        token: token,
        userId: userId,
      );

  const _BackgroundRefreshResult.unauthorized()
    : this._(status: _BackgroundRefreshStatus.unauthorized);

  const _BackgroundRefreshResult.transientFailure()
    : this._(status: _BackgroundRefreshStatus.transientFailure);
}

bool get _isSupportedPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

Uri _apiUri(String path) {
  final base = _apiBaseUrl.endsWith('/') ? _apiBaseUrl : '$_apiBaseUrl/';
  return Uri.parse(base).resolve(path);
}

int? _parseId(dynamic value) {
  if (value is int) return value;
  return int.tryParse(value?.toString() ?? '');
}

// --------------------------------------------------
// NOTIFICATION INITIALIZATION
// --------------------------------------------------

Future<void> _initializeNotifications(
  FlutterLocalNotificationsPlugin plugin, {
  bool handleTaps = false,
}) async {
  await plugin.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    ),
    onDidReceiveNotificationResponse: handleTaps
        ? (details) => _handleNotificationPayload(details.payload)
        : null,
  );

  if (handleTaps) {
    final launchDetails = await plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true) {
      _handleNotificationPayload(launchDetails?.notificationResponse?.payload);
    }
  }

  final androidPlugin = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  await androidPlugin?.createNotificationChannel(_messageChannel);
}

@pragma('vm:entry-point')
Future<bool> _onIosBackground(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  return true;
}

Future<void> initializeBackgroundService() async {
  if (!_isSupportedPlatform) return;

  try {
    final notifications = FlutterLocalNotificationsPlugin();
    await _initializeNotifications(notifications, handleTaps: true);

    final service = FlutterBackgroundService();
    await service.configure(
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: onStart,
        onBackground: _onIosBackground,
      ),
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: false,
        autoStartOnBoot: false,
        isForegroundMode: true,
        initialNotificationTitle: 'Payamzone',
        initialNotificationContent: 'Preparing message connection...',
        foregroundServiceNotificationId: _foregroundServiceNotificationId,
        foregroundServiceTypes: [AndroidForegroundType.dataSync],
      ),
    );
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _lastKnownForeground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;

    await _visibilityRequestSubscription?.cancel();
    _visibilityRequestSubscription = service.on('requestAppVisibility').listen((
      _,
    ) {
      updateBackgroundAppVisibility(_lastKnownForeground);
    });

    _backgroundServiceInitialized = true;
  } catch (error) {
    debugPrint('[Payamzone Background] Initialization skipped: $error');
  }
}

// Call from the UI isolate, not from onStart.
Future<void> requestMessageNotificationPermission() async {
  if (!_isSupportedPlatform) return;

  try {
    final plugin = FlutterLocalNotificationsPlugin();
    final androidPlugin = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.requestNotificationsPermission();

    final iosPlugin = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    await iosPlugin?.requestPermissions(alert: true, badge: true, sound: true);
  } catch (error) {
    debugPrint('[Payamzone Background] Permission request skipped: $error');
  }
}

// --------------------------------------------------
// BACKGROUND ISOLATE
// --------------------------------------------------

@pragma('vm:entry-point')
Future<void> onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  final notifications = FlutterLocalNotificationsPlugin();
  await _initializeNotifications(notifications);

  const storage = FlutterSecureStorage();
  final client = http.Client();

  String token = await storage.read(key: 'access_token') ?? '';
  final initialRefreshToken = await storage.read(key: 'refresh_token');
  int? userId = _parseId(await storage.read(key: 'user_id'));

  if (token.isEmpty &&
      (initialRefreshToken == null || initialRefreshToken.isEmpty)) {
    debugPrint('[Payamzone Background] No credentials found.');
    client.close();
    await service.stopSelf();
    return;
  }

  // Default to false so notifications still fire if the OS restarts this
  // service while the UI process is killed. If the UI is alive, it replies
  // immediately to `requestAppVisibility` below.
  bool appIsForeground = false;
  bool stopped = false;
  bool isSyncingRooms = false;
  Future<_BackgroundRefreshResult>? refreshInFlight;

  io.Socket? socket;
  final Set<int> joinedRoomIds = {};
  final Map<int, String> roomNames = {};
  final Queue<int> recentNotificationOrder = Queue<int>();
  final Set<int> recentNotificationIds = {};
  Timer? roomSyncTimer;
  Timer? authRetryTimer;
  StreamSubscription<Map<String, dynamic>?>? visibilitySubscription;
  StreamSubscription<Map<String, dynamic>?>? stopSubscription;

  void updateServiceStatus(String content) {
    if (stopped) return;
    if (service is AndroidServiceInstance) {
      unawaited(
        service.setForegroundNotificationInfo(
          title: 'Payamzone',
          content: content,
        ),
      );
    }
  }

  Future<void> shutdown() async {
    if (stopped) return;
    stopped = true;
    roomSyncTimer?.cancel();
    roomSyncTimer = null;
    authRetryTimer?.cancel();
    authRetryTimer = null;

    await visibilitySubscription?.cancel();
    await stopSubscription?.cancel();

    socket?.disconnect();
    socket?.dispose();
    socket = null;
    client.close();

    await service.stopSelf();
  }

  Future<_BackgroundRefreshResult> refreshAccessToken({
    required String failedToken,
  }) async {
    try {
      final storedUserId = await storage.read(key: 'user_id');
      final parsedStoredUserId = _parseId(storedUserId);
      if (storedUserId == null ||
          storedUserId.isEmpty ||
          (userId != null && parsedStoredUserId != userId)) {
        return const _BackgroundRefreshResult.unauthorized();
      }

      final storedAccessToken = await storage.read(key: 'access_token');
      if (failedToken.isNotEmpty &&
          storedAccessToken != null &&
          storedAccessToken.isNotEmpty &&
          storedAccessToken != failedToken) {
        return _BackgroundRefreshResult.updated(
          storedAccessToken,
          userId: parsedStoredUserId,
        );
      }

      final refreshToken = await storage.read(key: 'refresh_token');
      if (refreshToken == null || refreshToken.isEmpty) {
        return const _BackgroundRefreshResult.unauthorized();
      }

      final response = await client
          .post(
            _apiUri('api/refresh'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $refreshToken',
            },
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 401 || response.statusCode == 403) {
        // Check whether the foreground UI isolate already rotated the tokens
        // while this refresh request was in flight before logging out.
        final currentRefresh = await storage.read(key: 'refresh_token');
        final currentAccess = await storage.read(key: 'access_token');
        final currentUserId = await storage.read(key: 'user_id');
        if (currentUserId == storedUserId &&
            currentAccess != null &&
            currentAccess.isNotEmpty &&
            (currentRefresh != refreshToken ||
                (failedToken.isNotEmpty && currentAccess != failedToken))) {
          return _BackgroundRefreshResult.updated(
            currentAccess,
            userId: parsedStoredUserId,
          );
        }
        debugPrint(
          '[Payamzone Background] Token refresh rejected: ${response.statusCode}',
        );
        return const _BackgroundRefreshResult.unauthorized();
      }

      if (response.statusCode != 200) {
        debugPrint(
          '[Payamzone Background] Token refresh failed temporarily: ${response.statusCode}',
        );
        return const _BackgroundRefreshResult.transientFailure();
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const _BackgroundRefreshResult.transientFailure();
      }

      final newToken = (decoded['token'] ?? decoded['access_token'])
          ?.toString();
      if (newToken == null || newToken.isEmpty) {
        return const _BackgroundRefreshResult.transientFailure();
      }

      final latestUserId = await storage.read(key: 'user_id');
      if (latestUserId != storedUserId) {
        return const _BackgroundRefreshResult.unauthorized();
      }

      final currentRefresh = await storage.read(key: 'refresh_token');
      if (currentRefresh != refreshToken) {
        final currentAccess = await storage.read(key: 'access_token');
        if (currentAccess != null && currentAccess.isNotEmpty) {
          return _BackgroundRefreshResult.updated(
            currentAccess,
            userId: parsedStoredUserId,
          );
        }
        return const _BackgroundRefreshResult.transientFailure();
      }

      final newRefreshToken = decoded['refresh_token']?.toString().trim();
      await storage.write(key: 'access_token', value: newToken);
      if (newRefreshToken != null && newRefreshToken.isNotEmpty) {
        await storage.write(key: 'refresh_token', value: newRefreshToken);
      }

      return _BackgroundRefreshResult.updated(
        newToken,
        userId: parsedStoredUserId,
      );
    } catch (error) {
      debugPrint('[Payamzone Background] Token refresh error: $error');
      return const _BackgroundRefreshResult.transientFailure();
    }
  }

  late Future<void> Function() connectSocket;
  late Future<_BackgroundRefreshStatus> Function({String? failedToken})
  refreshAndReconnect;

  void scheduleSocketReconnect() {
    if (stopped || authRetryTimer?.isActive == true) return;
    authRetryTimer = Timer(const Duration(seconds: 15), () {
      authRetryTimer = null;
      if (!stopped && socket == null) {
        unawaited(connectSocket());
      }
    });
  }

  Future<void> syncRooms() async {
    final currentSocket = socket;
    if (stopped ||
        appIsForeground ||
        isSyncingRooms ||
        currentSocket?.connected != true) {
      return;
    }

    isSyncingRooms = true;
    try {
      final latestAccessToken = await storage.read(key: 'access_token');
      final latestUserId = _parseId(await storage.read(key: 'user_id'));
      if (latestAccessToken == null ||
          latestAccessToken.isEmpty ||
          (userId != null && latestUserId != userId)) {
        await shutdown();
        return;
      }
      if (latestAccessToken != token) {
        token = latestAccessToken;
        await connectSocket();
        return;
      }

      final requestToken = token;
      final response = await client
          .get(
            _apiUri('api/rooms'),
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer $requestToken',
            },
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 401) {
        final status = await refreshAndReconnect(failedToken: requestToken);
        if (status == _BackgroundRefreshStatus.unauthorized) {
          await shutdown();
        }
        return;
      }

      if (response.statusCode != 200) {
        debugPrint(
          '[Payamzone Background] Room request failed: ${response.statusCode}',
        );
        return;
      }

      // A token refresh can replace the socket while this HTTP request is in
      // flight. Never join rooms on the disposed socket captured above.
      if (socket != currentSocket || currentSocket?.connected != true) return;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['rooms'] is! List) {
        debugPrint('[Payamzone Background] Invalid rooms response.');
        return;
      }

      final serverRoomIds = <int>{};
      for (final item in decoded['rooms']) {
        if (item is! Map) continue;
        final room = Map<String, dynamic>.from(item);
        final roomId = _parseId(room['id'] ?? room['room_id']);
        if (roomId == null) continue;

        serverRoomIds.add(roomId);
        roomNames[roomId] = room['name']?.toString() ?? 'New message';

        if (joinedRoomIds.add(roomId)) {
          currentSocket?.emit('join_room', {'room_id': roomId});
        }
      }

      joinedRoomIds.removeWhere((id) => !serverRoomIds.contains(id));
    } catch (error) {
      debugPrint('[Payamzone Background] Room synchronization error: $error');
    } finally {
      isSyncingRooms = false;
      if (!stopped && socket != currentSocket && socket?.connected == true) {
        unawaited(syncRooms());
      }
    }
  }

  Future<void> showIncomingNotification(Map<String, dynamic> message) async {
    if (appIsForeground || stopped) return;

    final senderId = _parseId(
      message['author_id'] ?? message['sender_id'] ?? message['user_id'],
    );
    if (userId != null && senderId == userId) {
      return;
    }

    final messageId = _parseId(message['id']);
    if (messageId != null) {
      if (!recentNotificationIds.add(messageId)) {
        return;
      }
      recentNotificationOrder.addLast(messageId);
      while (recentNotificationOrder.length > _maxTrackedNotificationIds) {
        recentNotificationIds.remove(recentNotificationOrder.removeFirst());
      }
    }

    final roomId = _parseId(
      message['room_id'] ?? message['room'] ?? message['roomId'],
    );
    final sender =
        (message['author'] ??
                message['sender'] ??
                (roomId == null ? null : roomNames[roomId]) ??
                'New message')
            .toString();
    final content =
        (message['content'] ?? message['message'] ?? message['text'] ?? '')
            .toString()
            .trim();

    if (content.isEmpty) return;

    final rawId =
        (messageId?.abs() ?? DateTime.now().millisecondsSinceEpoch) %
        2147483646;
    final notificationId = rawId == _foregroundServiceNotificationId
        ? _foregroundServiceNotificationId + 1
        : (rawId == 0 ? 1 : rawId);

    await notifications.show(
      notificationId,
      sender,
      content,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _messageChannelId,
          'Messages',
          channelDescription: 'Notifications for incoming Payamzone messages.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: roomId?.toString(),
    );
  }

  refreshAndReconnect = ({String? failedToken}) {
    if (stopped) return Future.value(_BackgroundRefreshStatus.transientFailure);

    // A room request and a socket error can both trigger refresh at once.
    // Share one operation so a second caller does not mistake the in-flight
    // refresh for a failed refresh and shut down the service.
    final effectiveFailedToken = failedToken ?? token;
    final existing = refreshInFlight;
    if (existing != null) {
      return existing.then((res) => res.status);
    }

    final future = () async {
      final result = await refreshAccessToken(
        failedToken: effectiveFailedToken,
      );
      if (stopped) return result;

      if (result.status == _BackgroundRefreshStatus.updated &&
          result.token != null) {
        token = result.token!;
        if (result.userId != null) {
          userId = result.userId;
        }
        await connectSocket();
      }
      return result;
    }();
    refreshInFlight = future;
    return future
        .whenComplete(() {
          if (identical(refreshInFlight, future)) refreshInFlight = null;
        })
        .then((res) => res.status);
  };

  connectSocket = () async {
    if (stopped || appIsForeground) return;

    final storedUserId = await storage.read(key: 'user_id');
    final parsedUserId = _parseId(storedUserId);
    if (storedUserId == null ||
        storedUserId.isEmpty ||
        (userId != null && parsedUserId != userId)) {
      await shutdown();
      return;
    }

    final latestAccess = await storage.read(key: 'access_token');
    if (latestAccess != null && latestAccess.isNotEmpty) {
      token = latestAccess;
    } else {
      token = '';
      final refreshResult = await refreshAccessToken(failedToken: '');
      if (stopped || appIsForeground) return;
      if (refreshResult.status == _BackgroundRefreshStatus.unauthorized) {
        await shutdown();
        return;
      }
      if (refreshResult.status == _BackgroundRefreshStatus.transientFailure ||
          refreshResult.token == null ||
          refreshResult.token!.isEmpty) {
        updateServiceStatus('Reconnecting to your chats...');
        scheduleSocketReconnect();
        return;
      }
      token = refreshResult.token!;
    }

    if (stopped || appIsForeground || token.isEmpty) return;

    authRetryTimer?.cancel();
    authRetryTimer = null;
    socket?.disconnect();
    socket?.dispose();
    joinedRoomIds.clear();

    final newSocket = io.io(
      _apiBaseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(5000)
          .enableForceNew()
          .setAuth({'token': token})
          .setExtraHeaders({
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          })
          .build(),
    );

    socket = newSocket;
    final socketToken = token;

    newSocket.onConnect((_) {
      if (!identical(socket, newSocket) || stopped) return;
      debugPrint('[Payamzone Background] Socket connected.');
      updateServiceStatus('Connected to your chats');
      joinedRoomIds.clear();
      unawaited(syncRooms());
    });

    newSocket.onDisconnect((_) {
      if (!identical(socket, newSocket) || stopped) return;
      debugPrint('[Payamzone Background] Socket disconnected.');
      updateServiceStatus('Reconnecting to your chats...');
    });

    newSocket.on('connect_error', (error) {
      if (!identical(socket, newSocket) || stopped) return;
      debugPrint('[Payamzone Background] Connection error: $error');

      if (SocketService.isAuthRejectionError(error)) {
        // Stop reconnection spam with the rejected token before refreshing.
        newSocket.disconnect();
        newSocket.dispose();
        if (identical(socket, newSocket)) {
          socket = null;
        }

        unawaited(() async {
          final status = await refreshAndReconnect(failedToken: socketToken);
          if (stopped) return;
          if (status == _BackgroundRefreshStatus.unauthorized) {
            await shutdown();
          } else if (status == _BackgroundRefreshStatus.transientFailure) {
            updateServiceStatus('Reconnecting to your chats...');
            scheduleSocketReconnect();
          }
        }());
      }
    });

    newSocket.on('new_message', (data) {
      if (!identical(socket, newSocket) || stopped) return;
      if (data is Map) {
        unawaited(showIncomingNotification(Map<String, dynamic>.from(data)));
      }
    });

    for (final event in _backgroundRoomEvents) {
      newSocket.on(event, (_) {
        if (!identical(socket, newSocket) || stopped) return;
        unawaited(syncRooms());
      });
    }

    newSocket.connect();
  };

  final initialVisibilityCompleter = Completer<void>();
  var startupCompleted = false;

  visibilitySubscription = service.on('appVisibility').listen((event) {
    final foreground = event?['foreground'];
    if (foreground is! bool) return;

    appIsForeground = foreground;
    if (!initialVisibilityCompleter.isCompleted) {
      initialVisibilityCompleter.complete();
    }
    if (stopped) return;

    if (foreground) {
      // Keep a single active Socket.IO connection in the foreground isolate,
      // even if this event arrives after the initial 200ms startup timeout.
      authRetryTimer?.cancel();
      authRetryTimer = null;
      socket?.disconnect();
      socket?.dispose();
      socket = null;
      joinedRoomIds.clear();
      updateServiceStatus('Connected in app');
    } else if (startupCompleted && socket == null) {
      unawaited(connectSocket());
    }
  });

  stopSubscription = service.on('stopService').listen((_) async {
    await shutdown();
  });

  // Ask the UI isolate (if running) for the latest visibility state and allow a
  // brief handshake window so we never open a duplicate foreground socket.
  service.invoke('requestAppVisibility');
  await initialVisibilityCompleter.future.timeout(
    const Duration(milliseconds: 200),
    onTimeout: () {},
  );

  startupCompleted = true;
  if (stopped) return;

  if (!appIsForeground) {
    await connectSocket();
    if (stopped) return;
  }

  roomSyncTimer = Timer.periodic(
    const Duration(minutes: 2),
    (_) => unawaited(syncRooms()),
  );
}

// --------------------------------------------------
// SERVICE CONTROLS (MAIN ISOLATE)
// --------------------------------------------------

Future<void> _enqueueControl(Future<void> Function() action) {
  final next = _controlQueue.then((_) => action());
  _controlQueue = next.catchError((Object _) {});
  return next;
}

Future<void> startBackgroundService() {
  if (!_isSupportedPlatform || !_backgroundServiceInitialized) {
    return Future.value();
  }

  _desiredRunning = true;
  final generation = _controlGeneration;
  return _enqueueControl(() => _performStartBackgroundService(generation));
}

/// Restarts the service after an account change so its socket is created with
/// the new secure-storage token instead of continuing as the previous user.
Future<void> restartBackgroundService() {
  if (!_isSupportedPlatform || !_backgroundServiceInitialized) {
    return Future.value();
  }

  _desiredRunning = true;
  final generation = ++_controlGeneration;
  return _enqueueControl(() => _performRestartBackgroundService(generation));
}

Future<void> _performRestartBackgroundService(int generation) async {
  try {
    final service = FlutterBackgroundService();
    if (await service.isRunning()) {
      service.invoke('stopService');
      for (var attempt = 0; attempt < 30; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (!await service.isRunning()) break;
      }
    }
    if (!_desiredRunning || generation != _controlGeneration) return;
    await _performStartBackgroundService(generation);
  } catch (error) {
    debugPrint('[Payamzone Background] Restart skipped: $error');
  }
}

Future<void> _performStartBackgroundService(int generation) async {
  try {
    if (!_desiredRunning || generation != _controlGeneration) return;
    await requestMessageNotificationPermission();
    if (!_desiredRunning || generation != _controlGeneration) return;

    final service = FlutterBackgroundService();
    if (!await service.isRunning()) {
      await service.startService();
    }

    if (!_desiredRunning || generation != _controlGeneration) {
      service.invoke('stopService');
      return;
    }

    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _lastKnownForeground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;
    updateBackgroundAppVisibility(_lastKnownForeground);
  } catch (error) {
    debugPrint('[Payamzone Background] Start skipped: $error');
  }
}

Future<void> stopBackgroundService() {
  if (!_isSupportedPlatform || !_backgroundServiceInitialized) {
    return Future.value();
  }

  _desiredRunning = false;
  _controlGeneration++;
  try {
    FlutterBackgroundService().invoke('stopService');
  } catch (error) {
    debugPrint('[Payamzone Background] Stop skipped: $error');
  }

  return _enqueueControl(() async {
    try {
      final service = FlutterBackgroundService();
      if (!_desiredRunning && await service.isRunning()) {
        service.invoke('stopService');
      }
    } catch (error) {
      debugPrint('[Payamzone Background] Queued stop skipped: $error');
    }
  });
}

void updateBackgroundAppVisibility(bool foreground) {
  _lastKnownForeground = foreground;
  if (!_isSupportedPlatform || !_backgroundServiceInitialized) return;

  try {
    FlutterBackgroundService().invoke('appVisibility', {
      'foreground': foreground,
    });
  } catch (error) {
    debugPrint('[Payamzone Background] Visibility update skipped: $error');
  }
}
