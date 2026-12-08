import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'constants.dart';
import 'database/chat_data.dart';
import 'screens/chat_screen.dart';
import 'screens/contact_screen.dart';
import 'screens/create_contact_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/registration_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme/theme_controller.dart';
import 'services/background_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeBackgroundService();
  final themeController = ThemeController();
  await themeController.load();
  runApp(PayamzoneApp(themeController: themeController));
}

class PayamzoneApp extends StatefulWidget {
  final ChatData? chatData;
  final ThemeController? themeController;

  const PayamzoneApp({super.key, this.chatData, this.themeController});

  @override
  State<PayamzoneApp> createState() => _PayamzoneAppState();
}

class _PayamzoneAppState extends State<PayamzoneApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  void _handleNotificationRoomTap(int roomId) {
    final navContext = _navigatorKey.currentContext;
    final navigator = _navigatorKey.currentState;
    if (navContext == null || navigator == null) return;

    final chatData = navContext.read<ChatData>();
    if (!chatData.network.isAuthenticated || chatData.activeRoomId == roomId) {
      return;
    }

    final matchingRooms = chatData.rooms.where((r) => r['id'] == roomId);
    final roomName = matchingRooms.isEmpty
        ? null
        : matchingRooms.first['name']?.toString();

    navigator.pushNamed(
      '/chat',
      arguments: {
        'net': chatData.network,
        'room': roomId,
        if (roomName != null && roomName.isNotEmpty) 'roomName': roomName,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        if (widget.chatData != null)
          ChangeNotifierProvider<ChatData>.value(value: widget.chatData!)
        else
          ChangeNotifierProvider<ChatData>(create: (_) => ChatData()),
        if (widget.themeController != null)
          ChangeNotifierProvider<ThemeController>.value(
            value: widget.themeController!,
          )
        else
          ChangeNotifierProvider<ThemeController>(
            create: (_) => ThemeController(),
          ),
      ],
      child: Selector<ChatData, bool>(
        selector: (_, chatData) => chatData.sessionExpired,
        builder: (context, sessionExpired, child) {
          if (sessionExpired) {
            final chatData = context.read<ChatData>();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!chatData.sessionExpired) return;
              chatData.acknowledgeSessionExpired();
              _navigatorKey.currentState?.pushNamedAndRemoveUntil(
                '/welcome',
                (route) => false,
              );
              _scaffoldMessengerKey.currentState?.showSnackBar(
                const SnackBar(
                  content: Text('Session expired. Please log in again.'),
                ),
              );
            });
          }
          return child!;
        },
        child: Consumer<ThemeController>(
          builder: (context, theme, _) => MaterialApp(
            navigatorKey: _navigatorKey,
            scaffoldMessengerKey: _scaffoldMessengerKey,
            title: kAppName,
            theme: theme.lightTheme,
            darkTheme: theme.darkTheme,
            themeMode: theme.themeMode,
            routes: {
              '/': (context) => const OnboardingScreen(),
              '/welcome': (context) => const WelcomeScreen(),
              '/login': (context) => const LoginScreen(),
              '/register': (context) => const RegistrationScreen(),
              '/chat_list': (context) => const MainShellScreen(),
              '/contact_list': (context) => const ContactScreen(),
              '/create_contact': (context) => const CreateContactScreen(),
              '/chat': (context) => const ChatScreen(),
              '/settings': (context) => const SettingsScreen(),
            },
            debugShowCheckedModeBanner: false,
            initialRoute: '/',
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    setNotificationTapHandler(_handleNotificationRoomTap);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    updateBackgroundAppVisibility(
      lifecycle == null || lifecycle == AppLifecycleState.resumed,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      updateBackgroundAppVisibility(true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      updateBackgroundAppVisibility(false);
    }
  }

  @override
  void dispose() {
    setNotificationTapHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
