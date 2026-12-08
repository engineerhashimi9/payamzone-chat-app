import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:bitcoin_project/database/chat_data.dart';
import 'package:bitcoin_project/database/chat_store.dart';
import 'package:bitcoin_project/network.dart';
import 'package:bitcoin_project/services/api_service.dart';
import 'package:bitcoin_project/services/auth_service.dart';
import 'package:bitcoin_project/services/background_service.dart';
import 'package:bitcoin_project/services/socket_service.dart';

class _InMemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> values = {};

  _InMemorySecureStorage();

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    return values[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    values.remove(key);
  }
}

class _OfflineNetwork extends Network {
  @override
  int? getUser() => 1;

  @override
  String getUserName() => 'Hashimi';

  @override
  bool get isAuthenticated => true;

  @override
  bool? get hasInternet => false;

  @override
  bool get isSocketConnected => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('AuthService token lifecycle', () {
    test(
      'login saves tokens and refreshes access token once for concurrent calls',
      () async {
        var refreshHits = 0;
        final client = MockClient((request) async {
          if (request.url.path.endsWith('api/login')) {
            return http.Response(
              jsonEncode({
                'token': 'access-1',
                'refresh_token': 'refresh-1',
                'user': {'id': 7, 'name': 'Hashimi', 'email': 'h@example.com'},
              }),
              200,
            );
          }
          if (request.url.path.endsWith('api/refresh')) {
            refreshHits++;
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return http.Response(jsonEncode({'access_token': 'access-2'}), 200);
          }
          return http.Response('Not found', 404);
        });

        final api = ApiService(baseUrl: 'https://example.com', client: client);
        final storage = _InMemorySecureStorage();
        final auth = AuthService(apiService: api, storage: storage);

        final session = await auth.login('h@example.com', 'secret');
        expect(session, isNotNull);
        expect(session!.accessToken, 'access-1');
        expect(storage.values['access_token'], 'access-1');
        expect(storage.values['refresh_token'], 'refresh-1');
        expect(storage.values['user_id'], '7');

        final results = await Future.wait([
          auth.refreshAccessToken(),
          auth.refreshAccessToken(),
        ]);
        expect(results, ['access-2', 'access-2']);
        expect(refreshHits, 1);
        expect(storage.values['access_token'], 'access-2');

        await auth.clearTokens();
        expect(storage.values.containsKey('access_token'), isFalse);
        expect(storage.values.containsKey('refresh_token'), isFalse);
        expect(storage.values.containsKey('user_id'), isFalse);
      },
    );

    test('refreshAccessToken returns null when refresh fails', () async {
      final client = MockClient((request) async {
        return http.Response('Unauthorized', 401);
      });
      final api = ApiService(baseUrl: 'https://example.com', client: client);
      final storage = _InMemorySecureStorage()
        ..values['user_id'] = '7'
        ..values['access_token'] = 'expired-access'
        ..values['refresh_token'] = 'expired-refresh';
      final auth = AuthService(apiService: api, storage: storage);

      final result = await auth.refreshAccessTokenWithStatus();
      expect(result.status, TokenRefreshStatus.unauthorized);
      expect(result.accessToken, isNull);
      expect(await auth.refreshAccessToken(), isNull);
    });

    test(
      'empty refresh_token string in refresh response preserves stored refresh_token',
      () async {
        final client = MockClient((request) async {
          return http.Response(
            jsonEncode({'access_token': 'fresh-access', 'refresh_token': ''}),
            200,
          );
        });
        final api = ApiService(baseUrl: 'https://example.com', client: client);
        final storage = _InMemorySecureStorage()
          ..values['user_id'] = '7'
          ..values['access_token'] = 'old-access'
          ..values['refresh_token'] = 'keep-refresh';
        final auth = AuthService(apiService: api, storage: storage);

        final result = await auth.refreshAccessTokenWithStatus(
          failedToken: 'old-access',
        );
        expect(result.status, TokenRefreshStatus.refreshed);
        expect(result.accessToken, 'fresh-access');
        expect(storage.values['refresh_token'], 'keep-refresh');
      },
    );

    test(
      'distinguishes transient refresh failure and adopts cross-isolate token',
      () async {
        var refreshHits = 0;
        final client = MockClient((request) async {
          refreshHits++;
          return http.Response('Service Unavailable', 503);
        });
        final api = ApiService(baseUrl: 'https://example.com', client: client);
        final storage = _InMemorySecureStorage()
          ..values['user_id'] = '7'
          ..values['access_token'] = 'access-1'
          ..values['refresh_token'] = 'refresh-1';
        final auth = AuthService(apiService: api, storage: storage);

        final transient = await auth.refreshAccessTokenWithStatus(
          failedToken: 'access-1',
        );
        expect(transient.status, TokenRefreshStatus.transientFailure);
        expect(transient.accessToken, isNull);
        expect(refreshHits, 1);

        // Simulate the background isolate writing a rotated access token.
        storage.values['access_token'] = 'access-from-bg';
        final adopted = await auth.refreshAccessTokenWithStatus(
          failedToken: 'access-1',
        );
        expect(adopted.status, TokenRefreshStatus.refreshed);
        expect(adopted.accessToken, 'access-from-bg');
        expect(refreshHits, 1);
      },
    );

    test(
      'restoreSession preserves offline session when only refresh_token is stored',
      () async {
        final client = MockClient((request) async {
          throw Exception('Network unreachable');
        });
        final api = ApiService(baseUrl: 'https://example.com', client: client);
        final storage = _InMemorySecureStorage()
          ..values['user_id'] = '7'
          ..values['refresh_token'] = 'refresh-only';
        final auth = AuthService(apiService: api, storage: storage);

        final session = await auth.restoreSession({
          'id': 7,
          'name': 'Hashimi',
          'email': 'h@example.com',
        });

        expect(session, isNotNull);
        expect(session!.userId, 7);
        expect(session.refreshToken, 'refresh-only');
        expect(storage.values['refresh_token'], 'refresh-only');
      },
    );

    test(
      'post-401 refresh re-check adopts credentials rotated by another isolate',
      () async {
        final storage = _InMemorySecureStorage()
          ..values['user_id'] = '7'
          ..values['access_token'] = 'access-1'
          ..values['refresh_token'] = 'refresh-1';

        final client = MockClient((request) async {
          // Simulate background isolate rotating storage while request was in flight.
          storage.values['access_token'] = 'access-bg';
          storage.values['refresh_token'] = 'refresh-bg';
          return http.Response('Refresh already consumed', 401);
        });
        final api = ApiService(baseUrl: 'https://example.com', client: client);
        final auth = AuthService(apiService: api, storage: storage);

        final result = await auth.refreshAccessTokenWithStatus(
          failedToken: 'access-1',
        );
        expect(result.status, TokenRefreshStatus.refreshed);
        expect(result.accessToken, 'access-bg');
      },
    );
  });

  group('ChatData offline queue and contacts', () {
    test(
      'queues message offline, updates room last_message, and handles retry',
      () async {
        final store = ChatDatabase.forTest();
        final net = _OfflineNetwork();
        final chatData = ChatData(database: store, network: net);
        addTearDown(chatData.dispose);

        await store.upsertRoom({
          'id': 15,
          'name': 'Team Room',
          'created_at': '2026-12-01T00:00:00Z',
        });
        chatData.enterRoom(15);

        await chatData.queueMessage(15, 'Offline hello');

        expect(chatData.messages.length, 1);
        expect(chatData.messages.first['content'], 'Offline hello');
        expect(chatData.messages.first['delivery_status'], 'pending');

        final rooms = await store.getRooms();
        expect(rooms.first['last_message'], 'Offline hello');

        final clientMsgId =
            chatData.messages.first['client_message_id'] as String;
        await chatData.retryMessage(clientMsgId);
        expect(chatData.messages.first['delivery_status'], 'pending');
      },
    );

    test('stores new contact locally as pending when offline', () async {
      final store = ChatDatabase.forTest();
      final net = _OfflineNetwork();
      final chatData = ChatData(database: store, network: net);
      addTearDown(chatData.dispose);

      await chatData.addContact({'name': 'Sara', 'email': 'sara@example.com'});

      expect(chatData.contacts.length, 1);
      expect(chatData.contacts.first['name'], 'Sara');
      expect(chatData.contacts.first['sync_status'], 'pending');
    });

    test(
      'rapid sequential queued messages do not collide on local IDs',
      () async {
        final store = ChatDatabase.forTest();
        final net = _OfflineNetwork();
        final chatData = ChatData(database: store, network: net);
        addTearDown(chatData.dispose);

        await store.upsertRoom({'id': 25, 'name': 'Rapid Room'});
        chatData.enterRoom(25);

        await chatData.queueMessage(25, 'First');
        await chatData.queueMessage(25, 'Second');
        await chatData.queueMessage(25, 'Third');

        expect(chatData.messages.length, 3);
        expect(chatData.messages.map((m) => m['content']).toList(), [
          'First',
          'Second',
          'Third',
        ]);
        final ids = chatData.messages.map((m) => m['id'] as int).toSet();
        expect(ids.length, 3);
      },
    );

    test(
      'keeps sent delivery status immutable and coerces blank client_message_id',
      () async {
        final store = ChatDatabase.forTest();
        addTearDown(store.close);
        await store.upsertRoom({'id': 40, 'name': 'Safety Room'});

        await store.upsertMessage({
          'id': 1001,
          'room_id': 40,
          'author_id': 1,
          'author': 'Me',
          'content': 'Already delivered',
          'client_message_id': 'cid-delivered',
          'delivery_status': 'sent',
          'created_at': '2026-12-01T00:00:00Z',
        });

        // A late ACK timeout or retry mark must not downgrade a sent message.
        expect(await store.markMessageSending('cid-delivered'), 0);
        expect(
          await store.updateMessageDelivery(
            'cid-delivered',
            'pending',
            error: 'timeout',
          ),
          0,
        );
        expect((await store.getMessage(1001))?['delivery_status'], 'sent');

        // Multiple messages with empty-string client_message_id must coexist.
        await store.upsertMessage({
          'id': 1002,
          'room_id': 40,
          'author_id': 2,
          'author': 'Alice',
          'content': 'First blank cid',
          'client_message_id': '',
          'created_at': '2026-12-01T00:01:00Z',
        });
        await store.upsertMessage({
          'id': 1003,
          'room_id': 40,
          'author_id': 2,
          'author': 'Alice',
          'content': 'Second blank cid',
          'client_message_id': '',
          'created_at': '2026-12-01T00:02:00Z',
        });

        final msgs = await store.getMessages(40);
        expect(msgs.length, 3);
        expect((await store.getMessage(1002))?['client_message_id'], isNull);
        expect((await store.getMessage(1003))?['client_message_id'], isNull);
      },
    );
  });

  group('SocketService auth error classification', () {
    test('matches auth rejections and ignores unrelated TLS errors', () {
      expect(
        SocketService.isAuthRejectionError({
          'message': 'Connection rejected by server',
        }),
        isTrue,
      );
      expect(
        SocketService.isAuthRejectionError({'code': 401, 'message': 'Denied'}),
        isTrue,
      );
      expect(
        SocketService.isAuthRejectionError('jwt expired for socket'),
        isTrue,
      );
      expect(
        SocketService.isAuthRejectionError('TLS certificate has expired'),
        isFalse,
      );
      expect(
        SocketService.isAuthRejectionError('Socket connection timed out'),
        isFalse,
      );
    });
  });

  group('BackgroundService platform safety', () {
    test(
      'control helpers safely no-op when background service is uninitialized',
      () async {
        await startBackgroundService();
        updateBackgroundAppVisibility(true);
        updateBackgroundAppVisibility(false);
        await restartBackgroundService();
        await stopBackgroundService();
      },
    );
  });
}
