import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

class SocketService {
  io.Socket? _socket;

  int? _activeRoomId;
  String? _connectedToken;
  bool _isConnected = false;
  bool _disposed = false;

  final _messageController = StreamController<Map<String, dynamic>>.broadcast();

  final _roomController = StreamController<Map<String, dynamic>>.broadcast();

  final _roomSyncController = StreamController<void>.broadcast();

  final _statusController = StreamController<bool>.broadcast();

  final _authRejectedController = StreamController<String>.broadcast();

  static const List<String> _roomLifecycleEvents = [
    'room_joined',
    'room_added',
    'new_room',
    'room_created',
    'added_to_room',
    'room_updated',
    'rooms_updated',
  ];

  bool get isConnected => _isConnected;

  int? get activeRoomId => _activeRoomId;

  Stream<bool> get statusStream => _statusController.stream;

  Stream<Map<String, dynamic>> get messageStream => _messageController.stream;

  Stream<Map<String, dynamic>> get roomStream => _roomController.stream;

  Stream<void> get roomSyncStream => _roomSyncController.stream;

  Stream<String> get authRejectedStream => _authRejectedController.stream;

  void connect({required String baseUrl, required String token}) {
    if (_disposed || token.isEmpty) return;

    // Avoid duplicate connections.
    if (_socket != null) {
      if (_connectedToken == token) return;

      disconnect(preserveActiveRoom: true);
    }

    _connectedToken = token;

    final socket = io.io(
      baseUrl,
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

    _socket = socket;

    socket.onConnect((_) {
      if (!identical(_socket, socket)) return;
      debugPrint('Socket connected');

      _updateStatus(true);

      // Restore the active room after reconnecting.
      if (_activeRoomId != null) {
        _emitJoinRoom(_activeRoomId!);
      }
    });

    socket.onDisconnect((_) {
      if (!identical(_socket, socket)) return;
      debugPrint('Socket disconnected');
      _updateStatus(false);
    });

    socket.on('connect_error', (error) {
      if (!identical(_socket, socket)) return;
      debugPrint('Socket connection error: $error');
      _updateStatus(false);

      final text = error?.toString().toLowerCase() ?? '';
      if (text.contains('rejected') ||
          text.contains('401') ||
          text.contains('unauthorized') ||
          text.contains('expired') ||
          text.contains('token')) {
        // Stop endless reconnection spam with a rejected token; let Network
        // attempt a token refresh or expire the session cleanly.
        disconnect(preserveActiveRoom: true);
        if (!_authRejectedController.isClosed) {
          _authRejectedController.add(token);
        }
      }
    });

    socket.on('new_message', (data) {
      if (!identical(_socket, socket)) return;
      if (data is Map && !_messageController.isClosed) {
        _messageController.add(Map<String, dynamic>.from(data));
      }
    });

    for (final event in _roomLifecycleEvents) {
      socket.on(event, (data) {
        if (!identical(_socket, socket)) return;
        if (data is Map && !_roomController.isClosed) {
          final payload = data['room'] is Map
              ? Map<String, dynamic>.from(data['room'] as Map)
              : Map<String, dynamic>.from(data);
          _roomController.add(payload);
        }
        if (!_roomSyncController.isClosed) {
          _roomSyncController.add(null);
        }
      });
    }

    socket.connect();
  }

  void _updateStatus(bool connected) {
    if (_isConnected == connected) return;

    _isConnected = connected;

    if (!_statusController.isClosed) {
      _statusController.add(connected);
    }
  }

  void joinRoom(int roomId) {
    _activeRoomId = roomId;
    _emitJoinRoom(roomId);
  }

  void leaveRoom([int? roomId]) {
    if (roomId == null || _activeRoomId == roomId) {
      _activeRoomId = null;
    }
  }

  void _emitJoinRoom(int roomId) {
    final socket = _socket;

    if (socket?.connected != true) {
      debugPrint('Waiting for socket connection');
      return;
    }

    socket!.emit('join_room', {'room_id': roomId});
  }

  Future<Map<String, dynamic>> sendMessage({
    required int roomId,
    required String message,
    required String clientMessageId,
  }) async {
    if (message.trim().isEmpty) {
      return {'status': 'error', 'reason': 'empty_message'};
    }

    final socket = _socket;

    if (socket?.connected != true) {
      return {'status': 'error', 'reason': 'not_connected'};
    }

    final payload = {
      'room_id': roomId,
      'message': message.trim(),
      'client_message_id': clientMessageId,
    };

    try {
      final response = await Future<Map<String, dynamic>>(() {
        final completer = Completer<Map<String, dynamic>>();

        socket!.emitWithAck(
          'send_message',
          payload,
          ack: (data) {
            if (completer.isCompleted) return;

            if (data is Map) {
              completer.complete(Map<String, dynamic>.from(data));
            } else {
              completer.complete({
                'status': 'error',
                'reason': 'invalid_acknowledgement',
              });
            }
          },
        );

        return completer.future;
      }).timeout(const Duration(seconds: 60));

      return response;
    } on TimeoutException {
      return {'status': 'error', 'reason': 'timeout'};
    } catch (error) {
      debugPrint('Sending message failed: $error');

      return {'status': 'error', 'reason': 'connection_error'};
    }
  }

  void disconnect({bool preserveActiveRoom = false}) {
    final socket = _socket;

    _socket = null;
    _connectedToken = null;
    if (!preserveActiveRoom) {
      _activeRoomId = null;
    }

    socket?.disconnect();
    socket?.dispose();

    _updateStatus(false);
  }

  void dispose() {
    if (_disposed) return;

    disconnect();
    _disposed = true;

    _messageController.close();
    _roomController.close();
    _roomSyncController.close();
    _statusController.close();
    _authRejectedController.close();
  }
}
