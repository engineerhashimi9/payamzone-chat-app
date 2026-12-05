import 'dart:async';
import 'dart:convert';
import 'dart:ui';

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
    ),
  );

  final androidPlugin = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  await androidPlugin?.createNotificationChannel(_messageChannel);
}

Future<void> initializeBackgroundService() async {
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
}

// Call from the UI isolate, not from onStart.
Future<void> requestMessageNotificationPermission() async {
  final plugin = FlutterLocalNotificationsPlugin();

  final androidPlugin = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  await androidPlugin?.requestNotificationsPermission();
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
  bool isRefreshing = false;

  io.Socket? socket;

  final Set<int> joinedRoomIds = {};
  final Map<int, String> roomNames = {};

  Timer? roomSyncTimer;

  // The main app tells this isolate when it becomes visible or hidden.
  service.on('appVisibility').listen((event) {
    final foreground = event?['foreground'];

    if (foreground is bool) {
      appIsForeground = foreground;
    }
  });

  // Update the persistent foreground-service notification.
  void updateServiceStatus(String content) {
    if (service is AndroidServiceInstance) {
      unawaited(
        service.setForegroundNotificationInfo(
          title: 'Payamzone',
          content: content,
        ),
      );
    }
  }

  // Stop everything cleanly when requested.
  service.on('stopService').listen((event) async {
    stopped = true;
    roomSyncTimer?.cancel();

    socket?.disconnect();
    socket?.dispose();
    client.close();

    await service.stopSelf();
  });

  // --------------------------------------------------
  // REFRESH ACCESS TOKEN
  // --------------------------------------------------

  Future<String?> refreshAccessToken() async {
    final refreshToken = await storage.read(key: 'refresh_token');

    if (refreshToken == null || refreshToken.isEmpty) {
      return null;
    }

    try {
      final response = await client.post(
        _apiUri('api/refresh'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $refreshToken',
        },
        body: jsonEncode({'refresh_token': refreshToken}),
      );

      if (response.statusCode != 200) {
        debugPrint(
          '[Payamzone Background] Token refresh failed: '
          '${response.statusCode}',
        );
        return null;
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map<String, dynamic>) {
        return null;
      }

      final newToken = (decoded['token'] ?? decoded['access_token'])
          ?.toString();

      if (newToken == null || newToken.isEmpty) {
        return null;
      }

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
  late Future<void> Function() refreshAndReconnect;

  // --------------------------------------------------
  // LOAD AND JOIN ALL USER ROOMS
  // --------------------------------------------------

  Future<void> syncRooms() async {
    final currentSocket = socket;

    if (stopped || currentSocket?.connected != true) {
      return;
    }

    try {
      final response = await client.get(
        _apiUri('api/rooms'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 401) {
        await refreshAndReconnect();
        return;
      }

      if (response.statusCode != 200) {
        debugPrint(
          '[Payamzone Background] Room request failed: '
          '${response.statusCode}',
        );
        return;
      }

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

        // Only join rooms that haven't already been joined
        // on this socket connection.
        if (joinedRoomIds.add(roomId)) {
          currentSocket?.emit('join_room', {'room_id': roomId});

          debugPrint('[Payamzone Background] Joined room: $roomId');
        }
      }
    } catch (error) {
      debugPrint('[Payamzone Background] Room synchronization error: $error');
    }
  }

  // --------------------------------------------------
  // DISPLAY INCOMING MESSAGE NOTIFICATION
  // --------------------------------------------------

  Future<void> showIncomingNotification(Map<String, dynamic> message) async {
    // Don't display system notifications while Payamzone is open.
    if (appIsForeground || stopped) return;

    final senderId = _parseId(
      message['author_id'] ?? message['sender_id'] ?? message['user_id'],
    );

    // Don't notify the user about their own messages.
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
      ),
      payload: roomId?.toString(),
    );

    debugPrint('[Payamzone Background] Notification displayed.');
  }

  // --------------------------------------------------
  // AUTHENTICATION RECOVERY
  // --------------------------------------------------

  refreshAndReconnect = () async {
    if (isRefreshing || stopped) return;

    isRefreshing = true;

    try {
      final refreshedToken = await refreshAccessToken();

      if (refreshedToken == null || stopped) {
        debugPrint('[Payamzone Background] Unable to refresh session.');
        return;
      }

      token = refreshedToken;

      await connectSocket();
    } finally {
      isRefreshing = false;
    }
  };

  // --------------------------------------------------
  // CONNECT SOCKET.IO
  // --------------------------------------------------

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
      debugPrint('[Payamzone Background] Socket connected.');

      updateServiceStatus('Connected to your chats');

      // Rejoin every room after connecting or reconnecting.
      joinedRoomIds.clear();

      unawaited(syncRooms());
    });

    newSocket.onDisconnect((_) {
      debugPrint('[Payamzone Background] Socket disconnected.');

      updateServiceStatus('Reconnecting to your chats...');
    });

    newSocket.on('connect_error', (error) {
      debugPrint('[Payamzone Background] Connection error: $error');

      final text = error?.toString().toLowerCase() ?? '';

      if (text.contains('401') ||
          text.contains('unauthorized') ||
          text.contains('expired') ||
          text.contains('token') ||
          text.contains('rejected')) {
        unawaited(refreshAndReconnect());
      }
    });

    // This event is already used by your main SocketService.
    newSocket.on('new_message', (data) {
      if (data is Map) {
        final message = Map<String, dynamic>.from(data);

        unawaited(showIncomingNotification(message));
      }
    });

    newSocket.connect();
  };

  // Initial connection.
  await connectSocket();

  // Refresh room subscriptions periodically so newly created
  // chat rooms are included without restarting the service.
  roomSyncTimer = Timer.periodic(
    const Duration(minutes: 2),
    (_) => unawaited(syncRooms()),
  );
}

// --------------------------------------------------
// SERVICE CONTROLS (MAIN ISOLATE)
// --------------------------------------------------

Future<void> startBackgroundService() async {
  await requestMessageNotificationPermission();

  final service = FlutterBackgroundService();

  if (!await service.isRunning()) {
    await service.startService();
  }
}

void stopBackgroundService() {
  FlutterBackgroundService().invoke('stopService');
}

void updateBackgroundAppVisibility(bool foreground) {
  FlutterBackgroundService().invoke('appVisibility', {
    'foreground': foreground,
  });
}
