import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as io;

// Keep this URL identical to Network's API_BASE_URL.
const String _apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://chat-app-server-l77o.onrender.com',
);

const String _messageChannelId = 'payamzone_messages';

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
  'rooms_updated',
];

bool _backgroundServiceInitialized = false;
Future<void>? _startInFlight;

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
  FlutterLocalNotificationsPlugin plugin,
) async {
  await plugin.initialize(
    const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    ),
  );

  final androidPlugin = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  await androidPlugin?.createNotificationChannel(_messageChannel);
}

Future<void> initializeBackgroundService() async {
  if (!_isSupportedPlatform) return;

  try {
    final notifications = FlutterLocalNotificationsPlugin();
    await _initializeNotifications(notifications);

    final service = FlutterBackgroundService();
    await service.configure(
      iosConfiguration: IosConfiguration(autoStart: false),
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: false,
        autoStartOnBoot: false,
        isForegroundMode: true,
        initialNotificationTitle: 'Payamzone',
        initialNotificationContent: 'Preparing message connection...',
        foregroundServiceNotificationId: 441,
        foregroundServiceTypes: [AndroidForegroundType.dataSync],
      ),
    );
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
  final userId = _parseId(await storage.read(key: 'user_id'));

  if (token.isEmpty) {
    debugPrint('[Payamzone Background] No access token found.');
    client.close();
    await service.stopSelf();
    return;
  }

  bool appIsForeground = true;
  bool stopped = false;
  bool isSyncingRooms = false;
  Future<bool>? refreshInFlight;

  io.Socket? socket;
  final Set<int> joinedRoomIds = {};
  final Map<int, String> roomNames = {};
  Timer? roomSyncTimer;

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

    socket?.disconnect();
    socket?.dispose();
    socket = null;
    client.close();

    await service.stopSelf();
  }

  service.on('appVisibility').listen((event) {
    final foreground = event?['foreground'];
    if (foreground is bool) {
      appIsForeground = foreground;
    }
  });

  service.on('stopService').listen((_) async {
    await shutdown();
  });

  Future<String?> refreshAccessToken() async {
    final refreshToken = await storage.read(key: 'refresh_token');
    if (refreshToken == null || refreshToken.isEmpty) {
      return null;
    }

    try {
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

      if (response.statusCode != 200) {
        debugPrint(
          '[Payamzone Background] Token refresh failed: ${response.statusCode}',
        );
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;

      final newToken = (decoded['token'] ?? decoded['access_token'])
          ?.toString();
      if (newToken == null || newToken.isEmpty) return null;

      final newRefreshToken = decoded['refresh_token']?.toString();
      await storage.write(key: 'access_token', value: newToken);
      if (newRefreshToken != null && newRefreshToken.isNotEmpty) {
        await storage.write(key: 'refresh_token', value: newRefreshToken);
      }

      return newToken;
    } catch (error) {
      debugPrint('[Payamzone Background] Token refresh error: $error');
      return null;
    }
  }

  late Future<void> Function() connectSocket;
  late Future<bool> Function() refreshAndReconnect;

  Future<void> syncRooms() async {
    final currentSocket = socket;
    if (stopped || isSyncingRooms || currentSocket?.connected != true) {
      return;
    }

    isSyncingRooms = true;
    try {
      final response = await client
          .get(
            _apiUri('api/rooms'),
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 401) {
        final refreshed = await refreshAndReconnect();
        if (!refreshed) {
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

      for (final item in decoded['rooms']) {
        if (item is! Map) continue;
        final room = Map<String, dynamic>.from(item);
        final roomId = _parseId(room['id'] ?? room['room_id']);
        if (roomId == null) continue;

        roomNames[roomId] = room['name']?.toString() ?? 'New message';

        if (joinedRoomIds.add(roomId)) {
          currentSocket?.emit('join_room', {'room_id': roomId});
        }
      }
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

    final messageId = _parseId(message['id']);
    final notificationId =
        messageId ??
        DateTime.now().millisecondsSinceEpoch.remainder(2147483647);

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

  refreshAndReconnect = () {
    if (stopped) return Future.value(false);

    // A room request and a socket error can both trigger refresh at once.
    // Share one operation so a second caller does not mistake the in-flight
    // refresh for a failed refresh and shut down the service.
    final existing = refreshInFlight;
    if (existing != null) return existing;

    final future = () async {
      final refreshedToken = await refreshAccessToken();
      if (refreshedToken == null || stopped) {
        debugPrint('[Payamzone Background] Unable to refresh session.');
        return false;
      }

      token = refreshedToken;
      await connectSocket();
      return true;
    }();
    refreshInFlight = future;
    return future.whenComplete(() {
      if (identical(refreshInFlight, future)) refreshInFlight = null;
    });
  };

  connectSocket = () async {
    if (stopped || token.isEmpty) return;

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

      final text = error?.toString().toLowerCase() ?? '';
      if (text.contains('401') ||
          text.contains('unauthorized') ||
          text.contains('expired') ||
          text.contains('token') ||
          text.contains('rejected')) {
        unawaited(() async {
          final refreshed = await refreshAndReconnect();
          if (!refreshed) {
            await shutdown();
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

  await connectSocket();

  roomSyncTimer = Timer.periodic(
    const Duration(minutes: 2),
    (_) => unawaited(syncRooms()),
  );
}

// --------------------------------------------------
// SERVICE CONTROLS (MAIN ISOLATE)
// --------------------------------------------------

Future<void> startBackgroundService() {
  if (!_isSupportedPlatform || !_backgroundServiceInitialized) {
    return Future.value();
  }

  final existing = _startInFlight;
  if (existing != null) return existing;

  final future = _performStartBackgroundService();
  _startInFlight = future;
  return future.whenComplete(() {
    if (identical(_startInFlight, future)) {
      _startInFlight = null;
    }
  });
}

/// Restarts the service after an account change so its socket is created with
/// the new secure-storage token instead of continuing as the previous user.
Future<void> restartBackgroundService() {
  if (!_isSupportedPlatform || !_backgroundServiceInitialized) {
    return Future.value();
  }

  final existing = _startInFlight;
  if (existing != null) {
    return existing.then((_) => restartBackgroundService());
  }

  final future = _performRestartBackgroundService();
  _startInFlight = future;
  return future.whenComplete(() {
    if (identical(_startInFlight, future)) _startInFlight = null;
  });
}

Future<void> _performRestartBackgroundService() async {
  try {
    final service = FlutterBackgroundService();
    if (await service.isRunning()) {
      service.invoke('stopService');
      for (var attempt = 0; attempt < 30; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (!await service.isRunning()) break;
      }
    }
    await _performStartBackgroundService();
  } catch (error) {
    debugPrint('[Payamzone Background] Restart skipped: $error');
  }
}

Future<void> _performStartBackgroundService() async {
  try {
    await requestMessageNotificationPermission();

    final service = FlutterBackgroundService();
    if (!await service.isRunning()) {
      await service.startService();
    }

    final lifecycle = WidgetsBinding.instance.lifecycleState;
    updateBackgroundAppVisibility(
      lifecycle == null || lifecycle == AppLifecycleState.resumed,
    );
  } catch (error) {
    debugPrint('[Payamzone Background] Start skipped: $error');
  }
}

void stopBackgroundService() {
  if (!_isSupportedPlatform || !_backgroundServiceInitialized) return;

  try {
    FlutterBackgroundService().invoke('stopService');
  } catch (error) {
    debugPrint('[Payamzone Background] Stop skipped: $error');
  }
}

void updateBackgroundAppVisibility(bool foreground) {
  if (!_isSupportedPlatform || !_backgroundServiceInitialized) return;

  try {
    FlutterBackgroundService().invoke('appVisibility', {
      'foreground': foreground,
    });
  } catch (error) {
    debugPrint('[Payamzone Background] Visibility update skipped: $error');
  }
}
