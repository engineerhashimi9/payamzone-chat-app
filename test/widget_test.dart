import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:bitcoin_project/database/chat_data.dart';
import 'package:bitcoin_project/database/chat_store.dart';
import 'package:bitcoin_project/main.dart';
import 'package:bitcoin_project/network.dart';
import 'package:bitcoin_project/screens/chat_screen.dart';
import 'package:bitcoin_project/screens/profile_screen.dart';
import 'package:bitcoin_project/screens/settings_screen.dart';
import 'package:bitcoin_project/theme/app_theme.dart';
import 'package:bitcoin_project/theme/theme_controller.dart';
import 'package:bitcoin_project/utils/message_utils.dart';

class _InMemoryChatStore implements ChatStore {
  Map<String, dynamic>? _user;
  final List<Map<String, dynamic>> _contacts = [];
  final List<Map<String, dynamic>> _rooms = [];
  final List<Map<String, dynamic>> _messages = [];
  final Map<String, String> _settings = {};

  @override
  Future<void> clearUserTokens() async {}

  @override
  Future<int> deleteUser() async {
    _user = null;
    return 1;
  }

  @override
  Future<List<Map<String, dynamic>>> getAllMessage() async =>
      List<Map<String, dynamic>>.from(_messages);

  @override
  Future<Map<String, dynamic>?> getContact(int id) async =>
      _contacts.where((c) => c['id'] == id).firstOrNull;

  @override
  Future<Map<String, dynamic>?> getContactByEmail(String email) async =>
      _contacts
          .where(
            (c) => c['email'].toString().toLowerCase() == email.toLowerCase(),
          )
          .firstOrNull;

  @override
  Future<List<Map<String, dynamic>>> getContacts() async =>
      List<Map<String, dynamic>>.from(_contacts);

  @override
  Future<Map<String, dynamic>?> getMessage(int id) async =>
      _messages.where((m) => m['id'] == id).firstOrNull;

  @override
  Future<List<Map<String, dynamic>>> getMessages(int roomId) async {
    final list = _messages
        .where((m) => m['room_id'] == roomId)
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    list.sort(compareMessagesChronologically);
    return list;
  }

  @override
  Future<List<Map<String, dynamic>>> getPendingContacts() async => [];

  @override
  Future<List<Map<String, dynamic>>> getPendingMessages() async => _messages
      .where((m) => m['delivery_status'] == 'pending')
      .map((m) => Map<String, dynamic>.from(m))
      .toList();

  @override
  Future<Map<String, dynamic>?> getRoom(int id) async =>
      _rooms.where((r) => r['id'] == id).firstOrNull;

  @override
  Future<List<Map<String, dynamic>>> getRooms() async =>
      List<Map<String, dynamic>>.from(_rooms);

  @override
  Future<String?> getSetting(String key) async => _settings[key];

  @override
  Future<Map<String, dynamic>?> getUser() async =>
      _user == null ? null : Map<String, dynamic>.from(_user!);

  @override
  Future<Map<String, dynamic>?> getUserAccessToken() async => null;

  @override
  Future<Map<String, dynamic>?> getUserRefreshToken() async => null;

  @override
  Future<int> insertContact(Map<String, dynamic> contact) async {
    _contacts.add(Map<String, dynamic>.from(contact));
    return 1;
  }

  @override
  Future<int> insertMessage(Map<String, dynamic> message) async {
    _messages.add(Map<String, dynamic>.from(message));
    return 1;
  }

  @override
  Future<int> insertRoom(Map<String, dynamic> room) async {
    _rooms.add(Map<String, dynamic>.from(room));
    return 1;
  }

  @override
  Future<int> insertUser(Map<String, dynamic> user) async {
    _user = Map<String, dynamic>.from(user);
    return 1;
  }

  @override
  Future<void> logoutUser() async {
    _user = null;
    _contacts.clear();
    _rooms.clear();
    _messages.clear();
  }

  @override
  Future<void> markContactSynced(String email) async {}

  @override
  Future<int> markMessageSending(String clientMessageId) async => 1;

  @override
  Future<void> recoverSendingMessages() async {}

  @override
  Future<void> setSetting(String key, String value) async {
    _settings[key] = value;
  }

  @override
  Future<int> updateContact(Map<String, dynamic> contact) async => 1;

  @override
  Future<int> updateMessageDelivery(
    String clientMessageId,
    String status, {
    String? error,
  }) async => 1;

  @override
  Future<int> updateRoom(Map<String, dynamic> room) async => 1;

  @override
  Future<void> updateRoomLastMessage(
    int roomId,
    String lastMessage, {
    String? updatedAt,
  }) async {
    final idx = _rooms.indexWhere((r) => r['id'] == roomId);
    if (idx != -1) {
      _rooms[idx]['last_message'] = lastMessage;
      _rooms[idx]['updated_at'] = normalizeTimestampString(updatedAt);
    }
  }

  @override
  Future<int> updateUser(Map<String, dynamic> user) async {
    _user = Map<String, dynamic>.from(user);
    return 1;
  }

  @override
  Future<int> upsertContact(Map<String, dynamic> contact) async => 1;

  @override
  Future<void> upsertContacts(
    List<Map<String, dynamic>> contacts, {
    bool pruneMissing = false,
  }) async {
    for (final contact in contacts) {
      await upsertContact(contact);
    }
  }

  @override
  Future<int> upsertMessage(Map<String, dynamic> message) async {
    _messages.removeWhere((m) => m['id'] == message['id']);
    _messages.add({
      ...message,
      'created_at': normalizeTimestampString(message['created_at']),
    });
    return message['id'] as int;
  }

  @override
  Future<void> upsertMessages(List<Map<String, dynamic>> messages) async {
    for (final message in messages) {
      await upsertMessage(message);
    }
  }

  @override
  Future<int> upsertRoom(Map<String, dynamic> room) async {
    _rooms.removeWhere((r) => r['id'] == room['id']);
    _rooms.add(Map<String, dynamic>.from(room));
    return room['id'] as int;
  }

  @override
  Future<void> upsertRooms(
    List<Map<String, dynamic>> rooms, {
    bool pruneMissing = false,
    Set<int> protectedRoomIds = const {},
  }) async {
    if (pruneMissing) {
      _rooms.removeWhere((r) => !protectedRoomIds.contains(r['id']));
    }
    for (final room in rooms) {
      await upsertRoom(room);
    }
  }
}

class _FakeAuthNetwork extends Network {
  final _expiredController = StreamController<void>.broadcast();
  bool _authed;
  List<Map<String, dynamic>> roomsToReturn = [];

  _FakeAuthNetwork({bool authenticated = true}) : _authed = authenticated;

  @override
  Stream<void> get sessionExpiredStream => _expiredController.stream;

  void triggerSessionExpired() {
    _authed = false;
    _expiredController.add(null);
  }

  @override
  int? getUser() => _authed ? 1 : null;

  @override
  String getUserName() => 'Me';

  @override
  bool get isAuthenticated => _authed;

  @override
  bool? get hasInternet => false;

  @override
  bool get isSocketConnected => false;

  @override
  void joinRoom(int roomId) {}

  @override
  void leaveRoom([int? roomId]) {}

  @override
  Future<void> logout() async {
    _authed = false;
  }

  @override
  Future<List<Map<String, dynamic>>> getUserRooms() async => roomsToReturn;

  @override
  Future<List<Map<String, dynamic>>> getUserContacts() async => [];

  @override
  Future<MessagePage> getMessagesPage(
    int roomId, {
    int limit = 50,
    int? beforeId,
  }) async {
    return const MessagePage(messages: [], hasMore: false);
  }

  @override
  void dispose() {
    _expiredController.close();
    super.dispose();
  }
}

void main() {
  late _InMemoryChatStore store;
  late ChatData chatData;
  late ThemeController themeController;

  setUp(() {
    store = _InMemoryChatStore();
    chatData = ChatData(
      database: store,
      network: _FakeAuthNetwork(authenticated: false),
    );
    themeController = ThemeController(store: store);
  });

  tearDown(() {
    chatData.dispose();
    themeController.dispose();
  });

  testWidgets('shows the Payamzone onboarding screen with author credit', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      PayamzoneApp(chatData: chatData, themeController: themeController),
    );
    await tester.pump();

    expect(find.text('Payamzone'), findsOneWidget);
    expect(find.text('Every moment, connected.'), findsOneWidget);
    expect(find.text('developed by hashimi'), findsOneWidget);
    expect(find.byType(Image), findsNWidgets(2));
  });

  testWidgets('automatically opens the welcome screen after ten seconds', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      PayamzoneApp(chatData: chatData, themeController: themeController),
    );
    await tester.pump();

    await tester.pump(const Duration(seconds: 9, milliseconds: 900));
    expect(find.text('Log In'), findsNothing);

    await tester.pump(const Duration(milliseconds: 100));
    await _finishSplashNavigation(tester);

    expect(find.text('Log In'), findsOneWidget);
    expect(find.text('Register'), findsOneWidget);
  });

  testWidgets('opens the login screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      PayamzoneApp(chatData: chatData, themeController: themeController),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await _finishSplashNavigation(tester);
    await tester.tap(find.text('Log In'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
  });

  testWidgets('opens the registration screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      PayamzoneApp(chatData: chatData, themeController: themeController),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await _finishSplashNavigation(tester);
    await tester.tap(find.text('Register'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
  });

  testWidgets(
    'opens settings screen, switches themes, and opens concise about sheet',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        PayamzoneApp(chatData: chatData, themeController: themeController),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      await _finishSplashNavigation(tester);

      await tester.tap(find.byTooltip('Theme & Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Color Theme'), findsOneWidget);

      await tester.tap(find.text('Dark').last);
      await tester.pumpAndSettle();
      expect(themeController.themeMode, ThemeMode.dark);

      await tester.tap(find.text('Emerald Mint'));
      await tester.pumpAndSettle();
      expect(themeController.colorThemeId, AppColorThemeId.emerald);

      await tester.scrollUntilVisible(
        find.text('About Payamzone'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Engineer Hashimi'), findsNothing);

      await tester.tap(find.text('About Payamzone'));
      await _finishSplashNavigation(tester);

      expect(find.text('Payamzone Messenger'), findsOneWidget);
      expect(find.text('Engineer Hashimi'), findsOneWidget);
      expect(find.text('developed by hashimi'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Engineer Hashimi'), findsNothing);
    },
  );

  testWidgets('logs out from settings screen and navigates to welcome', (
    WidgetTester tester,
  ) async {
    final fakeNetwork = _FakeAuthNetwork();
    final authedChatData = ChatData(database: store, network: fakeNetwork);
    addTearDown(authedChatData.dispose);

    await tester.pumpWidget(
      PayamzoneApp(chatData: authedChatData, themeController: themeController),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await _finishSplashNavigation(tester);

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    final settingsLogout = find.descendant(
      of: find.byType(SettingsScreen),
      matching: find.text('Log out'),
    );
    await tester.scrollUntilVisible(
      settingsLogout,
      300,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(settingsLogout);
    await tester.pumpAndSettle();

    expect(find.text('Log out?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();

    expect(fakeNetwork.isAuthenticated, isFalse);
    expect(find.text('Log In'), findsOneWidget);
    expect(find.text('Register'), findsOneWidget);
  });

  testWidgets('ChatScreen displays messages in strict chronological order', (
    WidgetTester tester,
  ) async {
    const roomId = 42;
    await store.upsertRoom({
      'id': roomId,
      'name': 'Alex',
      'created_at': '2026-12-01T05:00:00.000Z',
    });
    await store.upsertMessage({
      'id': 2,
      'room_id': roomId,
      'author_id': 1,
      'author': 'Me',
      'content': 'Second reply',
      'created_at': '2026-12-01T05:05:00.000Z',
    });
    await store.upsertMessage({
      'id': 1,
      'room_id': roomId,
      'author_id': 2,
      'author': 'Alex',
      'content': 'First hello',
      'created_at': '2026-12-01 05:00:00',
    });

    final fakeNetwork = _FakeAuthNetwork();
    final fakeChatData = ChatData(database: store, network: fakeNetwork);
    addTearDown(fakeChatData.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatData>.value(value: fakeChatData),
          ChangeNotifierProvider<ThemeController>.value(value: themeController),
        ],
        child: Consumer<ThemeController>(
          builder: (context, theme, _) => MaterialApp(
            theme: theme.lightTheme,
            darkTheme: theme.darkTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          settings: RouteSettings(
                            arguments: {
                              'net': fakeNetwork,
                              'room': roomId,
                              'roomName': 'Alex',
                            },
                          ),
                          builder: (_) => const ChatScreen(),
                        ),
                      );
                    },
                    child: const Text('Open Chat'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Chat'));
    await tester.pumpAndSettle();

    final firstDy = tester.getTopLeft(find.text('First hello')).dy;
    final secondDy = tester.getTopLeft(find.text('Second reply')).dy;
    expect(firstDy, lessThan(secondDy));
  });

  testWidgets('ProfileScreen renders ListTiles without Material assertions', (
    WidgetTester tester,
  ) async {
    await store.insertUser({
      'id': 1,
      'name': 'Taylor',
      'email': 'taylor@example.com',
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatData>.value(value: chatData),
          ChangeNotifierProvider<ThemeController>.value(value: themeController),
        ],
        child: Consumer<ThemeController>(
          builder: (context, theme, _) => MaterialApp(
            theme: theme.lightTheme,
            darkTheme: theme.darkTheme,
            home: const Scaffold(body: ProfileScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Appearance & Theme'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Privacy'), findsOneWidget);

    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('OK'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  });

  testWidgets('redirects to welcome screen when session expires on 401', (
    WidgetTester tester,
  ) async {
    final fakeNetwork = _FakeAuthNetwork();
    final authedChatData = ChatData(database: store, network: fakeNetwork);
    addTearDown(authedChatData.dispose);

    await tester.pumpWidget(
      PayamzoneApp(chatData: authedChatData, themeController: themeController),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    await _finishSplashNavigation(tester);

    expect(find.byType(NavigationBar), findsOneWidget);

    fakeNetwork.triggerSessionExpired();
    await tester.pumpAndSettle();

    expect(find.text('Log In'), findsOneWidget);
    expect(find.text('Register'), findsOneWidget);
  });

  testWidgets(
    'filters chats by search and queues a new message in ChatScreen',
    (WidgetTester tester) async {
      final fakeNetwork = _FakeAuthNetwork()
        ..roomsToReturn = [
          {
            'id': 10,
            'name': 'Design Team',
            'last_message': 'Mockups ready',
            'created_at': '2026-12-01T08:00:00Z',
          },
          {
            'id': 20,
            'name': 'Backend Sync',
            'last_message': 'API live',
            'created_at': '2026-12-01T09:00:00Z',
          },
        ];
      final authedChatData = ChatData(database: store, network: fakeNetwork);
      addTearDown(authedChatData.dispose);

      await tester.pumpWidget(
        PayamzoneApp(
          chatData: authedChatData,
          themeController: themeController,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      await _finishSplashNavigation(tester);

      expect(find.text('Design Team'), findsOneWidget);
      expect(find.text('Backend Sync'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Backend');
      await tester.pumpAndSettle();

      expect(find.text('Design Team'), findsNothing);
      expect(find.text('Backend Sync'), findsOneWidget);

      await tester.tap(find.text('Backend Sync'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Deploying release');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(find.text('Deploying release'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
    },
  );

  testWidgets('resolves Chat # placeholder room title from ChatData.rooms', (
    WidgetTester tester,
  ) async {
    const roomId = 99;
    await store.upsertRoom({
      'id': roomId,
      'name': 'Engineering Hub',
      'created_at': '2026-12-01T05:00:00.000Z',
    });

    final fakeNetwork = _FakeAuthNetwork();
    final fakeChatData = ChatData(database: store, network: fakeNetwork);
    addTearDown(fakeChatData.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatData>.value(value: fakeChatData),
          ChangeNotifierProvider<ThemeController>.value(value: themeController),
        ],
        child: Consumer<ThemeController>(
          builder: (context, theme, _) => MaterialApp(
            theme: theme.lightTheme,
            darkTheme: theme.darkTheme,
            home: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      settings: RouteSettings(
                        arguments: {
                          'net': fakeNetwork,
                          'room': roomId,
                          'roomName': 'Chat #$roomId',
                        },
                      ),
                      builder: (_) => const ChatScreen(),
                    ),
                  );
                },
                child: const Text('Open Placeholder'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Placeholder'));
    await tester.pumpAndSettle();

    expect(find.text('Engineering Hub'), findsOneWidget);
  });
}

Future<void> _finishSplashNavigation(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
