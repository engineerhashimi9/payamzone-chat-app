import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:bitcoin_project/database/chat_data.dart';
import 'package:bitcoin_project/database/chat_store.dart';
import 'package:bitcoin_project/network.dart';
import 'package:bitcoin_project/theme/app_theme.dart';
import 'package:bitcoin_project/theme/theme_controller.dart';
import 'package:bitcoin_project/utils/message_utils.dart';

class _SyncTestNetwork extends Network {
  final _roomSyncController = StreamController<void>.broadcast();
  final _incomingRoomController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _incomingMsgController =
      StreamController<Map<String, dynamic>>.broadcast();

  List<Map<String, dynamic>> serverRooms = [];
  int getUserRoomsCalls = 0;

  @override
  bool get isAuthenticated => true;

  @override
  bool? get hasInternet => true;

  @override
  int? getUser() => 1;

  @override
  Stream<void> get roomSyncStream => _roomSyncController.stream;

  @override
  Stream<Map<String, dynamic>> get incomingRoomStream =>
      _incomingRoomController.stream;

  @override
  Stream<Map<String, dynamic>> get incomingMessageStream =>
      _incomingMsgController.stream;

  @override
  Future<List<Map<String, dynamic>>> getUserRooms() async {
    getUserRoomsCalls++;
    return serverRooms;
  }

  @override
  Future<List<Map<String, dynamic>>> getUserContacts() async => [];

  void emitRoomSync() => _roomSyncController.add(null);

  void emitIncomingMessage(Map<String, dynamic> msg) =>
      _incomingMsgController.add(msg);

  @override
  void dispose() {
    _roomSyncController.close();
    _incomingRoomController.close();
    _incomingMsgController.close();
    super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('acknowledging a pending message preserves its position', () async {
    final store = ChatDatabase.forTest();
    final now = DateTime.now().toUtc();
    final timestamp = now.microsecondsSinceEpoch;
    final roomId = timestamp + 100;
    final clientMessageId = 'ordering-test-$timestamp';
    final queuedAt = now.toIso8601String();

    await store.upsertRoom({
      'id': roomId,
      'name': 'Ordering test',
      'created_at': queuedAt,
    });

    await store.upsertMessage({
      'id': timestamp + 1,
      'room_id': roomId,
      'author_id': 2,
      'author': 'Other user',
      'content': 'Earlier message',
      'created_at': now.subtract(const Duration(minutes: 1)).toIso8601String(),
      'delivery_status': 'sent',
    });

    await store.upsertMessage({
      'id': -timestamp,
      'room_id': roomId,
      'author_id': 1,
      'author': 'Me',
      'content': 'Queued message',
      'client_message_id': clientMessageId,
      'created_at': queuedAt,
      'delivery_status': 'pending',
    });

    await store.upsertMessage({
      'id': timestamp + 2,
      'room_id': roomId,
      'author_id': 1,
      'author': 'Me',
      'content': 'Queued message',
      'client_message_id': clientMessageId,
      'created_at': now.subtract(const Duration(minutes: 2)).toIso8601String(),
      'delivery_status': 'sent',
    });

    final messages = await store.getMessages(roomId);

    expect(messages.map((message) => message['content']).toList(), [
      'Earlier message',
      'Queued message',
    ]);
    expect(messages.last['created_at'], queuedAt);
    expect(messages.last['delivery_status'], 'sent');
  });

  test('normalizes mixed server date formats into true UTC order', () async {
    final store = ChatDatabase.forTest();
    const roomId = 77;

    // 1. Naive SQL timestamp (no Z) -> 05:00:00 UTC
    await store.upsertMessage({
      'id': 1,
      'room_id': roomId,
      'author_id': 2,
      'author': 'Alice',
      'content': 'First (SQL)',
      'created_at': '2026-12-01 05:00:00',
    });

    // 2. RFC-1123 HTTP GMT timestamp -> 05:05:00 UTC
    await store.upsertMessage({
      'id': 2,
      'room_id': roomId,
      'author_id': 2,
      'author': 'Alice',
      'content': 'Second (RFC)',
      'created_at': 'Tue, 01 Dec 2026 05:05:00 GMT',
    });

    // 3. Naive ISO timestamp without Z -> 05:10:00 UTC
    await store.upsertMessage({
      'id': 3,
      'room_id': roomId,
      'author_id': 1,
      'author': 'Me',
      'content': 'Third (Naive ISO)',
      'created_at': '2026-12-01T05:10:00',
    });

    // 4. Explicit UTC ISO timestamp -> 05:15:00 UTC
    await store.upsertMessage({
      'id': -500,
      'room_id': roomId,
      'author_id': 1,
      'author': 'Me',
      'content': 'Fourth (Queued UTC)',
      'client_message_id': 'c-4',
      'created_at': '2026-12-01T05:15:00.000Z',
      'delivery_status': 'pending',
    });

    final messages = await store.getMessages(roomId);
    expect(messages.map((m) => m['content']).toList(), [
      'First (SQL)',
      'Second (RFC)',
      'Third (Naive ISO)',
      'Fourth (Queued UTC)',
    ]);
  });

  test('tie-breaker keeps negative local IDs in creation order', () {
    const sameTimestamp = '2026-12-01T05:20:00.000Z';
    final messages = [
      {'id': -200, 'created_at': sameTimestamp, 'content': 'Second queued'},
      {'id': -100, 'created_at': sameTimestamp, 'content': 'First queued'},
      {'id': 10, 'created_at': sameTimestamp, 'content': 'Server confirmed'},
    ]..sort(compareMessagesChronologically);

    expect(messages.map((m) => m['content']).toList(), [
      'Server confirmed',
      'First queued',
      'Second queued',
    ]);
  });

  test('ThemeController persists theme mode and color preset', () async {
    final store = ChatDatabase.forTest();
    final controller = ThemeController(store: store);

    await controller.setThemeMode(ThemeMode.dark);
    await controller.setColorTheme(AppColorThemeId.violet);

    final reloaded = ThemeController(store: store);
    await reloaded.load();

    expect(reloaded.themeMode, ThemeMode.dark);
    expect(reloaded.colorThemeId, AppColorThemeId.violet);
  });

  test('batch upsertRooms orders most recently active room first', () async {
    final store = ChatDatabase.forTest();
    await store.upsertRooms([
      {
        'id': 1,
        'name': 'Older chat',
        'created_at': '2026-12-01T01:00:00Z',
        'last_message': 'Hi',
      },
      {
        'id': 2,
        'name': 'Newer chat',
        'created_at': '2026-12-01T02:00:00Z',
        'last_message': 'Hey',
      },
    ]);

    await store.updateRoomLastMessage(
      1,
      'Latest ping',
      updatedAt: '2026-12-01T03:00:00Z',
    );

    final rooms = await store.getRooms();
    expect(rooms.map((r) => r['id']).toList(), [1, 2]);
    expect(rooms.first['last_message'], 'Latest ping');
  });

  test(
    'ChatData auto-syncs rooms when added to a room or messaged in a new room',
    () async {
      final store = ChatDatabase.forTest();
      final net = _SyncTestNetwork();
      final chatData = ChatData(database: store, network: net);
      addTearDown(chatData.dispose);

      // Simulate another user adding this user to room 101 and server pushing sync.
      net.serverRooms = [
        {
          'id': 101,
          'name': 'Project Alpha',
          'is_group': 1,
          'last_message': 'Welcome!',
          'created_at': '2026-12-01T04:00:00Z',
        },
      ];
      net.emitRoomSync();
      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(
        chatData.rooms.any(
          (r) => r['id'] == 101 && r['name'] == 'Project Alpha',
        ),
        isTrue,
      );

      // Simulate receiving a message for another new room 202 before rooms refresh.
      net.serverRooms = [
        ...net.serverRooms,
        {
          'id': 202,
          'name': 'Jordan',
          'is_group': 0,
          'last_message': 'Ping!',
          'created_at': '2026-12-01T05:00:00Z',
        },
      ];
      net.emitIncomingMessage({
        'id': 9001,
        'room_id': 202,
        'author_id': 9,
        'author': 'Jordan',
        'content': 'Ping!',
        'created_at': '2026-12-01T05:00:00Z',
      });
      await Future<void>.delayed(const Duration(milliseconds: 120));

      final room202 = chatData.rooms.firstWhere((r) => r['id'] == 202);
      expect(room202['name'], 'Jordan');
      expect(room202['last_message'], 'Ping!');
    },
  );

  test(
    'getRooms and updateRoomLastMessage handle sub-millisecond timestamps and batch contacts',
    () async {
      final store = ChatDatabase.forTest();
      await store.upsertRooms([
        {
          'id': 1,
          'name': 'Room A',
          'created_at': '2026-12-01T05:00:00.123Z',
          'last_message': 'Millisecond msg',
        },
        {
          'id': 2,
          'name': 'Room B',
          'created_at': '2026-12-01T05:00:00.123456Z',
          'last_message': 'Microsecond msg',
        },
      ]);

      final rooms = await store.getRooms();
      expect(rooms.map((r) => r['id']).toList(), [2, 1]);

      // An older timestamp must not overwrite a newer room preview.
      await store.updateRoomLastMessage(
        2,
        'Stale replayed ping',
        updatedAt: '2026-12-01T05:00:00.123Z',
      );
      final updatedRoom2 = await store.getRoom(2);
      expect(updatedRoom2?['last_message'], 'Microsecond msg');

      await store.upsertContacts([
        {'id': '11', 'name': 'Zara', 'email': 'zara@example.com'},
        {'id': 12, 'name': 'Omar', 'email': 'omar@example.com'},
      ]);
      final contacts = await store.getContacts();
      expect(contacts.length, 2);
      expect(contacts.any((c) => c['id'] == 11), isTrue);

      // Stub rooms without timestamps should allow server previews to populate.
      await store.upsertRoom({'id': 30, 'name': 'Stub Room'});
      await store.upsertRooms([
        {
          'id': 30,
          'name': 'Stub Room',
          'last_message': 'Yesterday ping',
          'updated_at': '2026-12-01T01:00:00Z',
        },
      ], pruneMissing: true);
      final prunedRooms = await store.getRooms();
      expect(prunedRooms.length, 1);
      expect(prunedRooms.first['id'], 30);
      expect(prunedRooms.first['last_message'], 'Yesterday ping');

      // Cascade delete removes room messages automatically.
      await store.upsertMessage({
        'id': 501,
        'room_id': 30,
        'author_id': 2,
        'author': 'Alice',
        'content': 'Cascade test',
        'created_at': '2026-12-01T01:00:00Z',
      });
      await store.upsertRooms([], pruneMissing: true);
      expect(await store.getMessages(30), isEmpty);

      // Pending local contacts survive pruneMissing syncs.
      await store.insertContact({
        'id': -99,
        'name': 'Offline Pending',
        'email': 'pending@example.com',
        'sync_status': 'pending',
      });
      await store.upsertContacts([
        {'id': 12, 'name': 'Omar', 'email': 'omar@example.com'},
      ], pruneMissing: true);
      final syncedAndPending = await store.getContacts();
      expect(syncedAndPending.map((c) => c['id']).toSet(), {-99, 12});

      await store.close();
    },
  );

  test(
    'ThemeController caches ThemeData instances and day labels handle DST',
    () async {
      final store = ChatDatabase.forTest();
      final controller = ThemeController(store: store);

      final light1 = controller.lightTheme;
      final light2 = controller.lightTheme;
      expect(identical(light1, light2), isTrue);

      await controller.setThemeMode(ThemeMode.dark);
      expect(identical(controller.lightTheme, light1), isTrue);

      await controller.setColorTheme(AppColorThemeId.rose);
      expect(identical(controller.lightTheme, light1), isFalse);

      expect(
        formatMessageDayLabel(
          DateTime(2026, 3, 8, 22, 0),
          now: DateTime(2026, 3, 9, 8, 0),
        ),
        'Yesterday',
      );
      await store.close();
    },
  );
}
