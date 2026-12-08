import 'dart:async';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../database/chat_data.dart';
import '../services/background_service.dart';
import '../theme/app_theme.dart';
import 'chat_list_screen.dart';
import 'contact_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _isAppForeground = true;
  Timer? _roomSyncTimer;
  late final List<Widget> _pages;

  static const _titles = ['Chats', 'Contacts', 'Profile', 'Settings'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _pages = [
      ChatListScreen(showAppBar: false, onOpenContacts: () => _selectTab(1)),
      const ContactScreen(showAppBar: false),
      ProfileScreen(onOpenSettings: () => _selectTab(3)),
      const SettingsScreen(showAppBar: false),
    ];

    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _isAppForeground =
        lifecycle == null || lifecycle == AppLifecycleState.resumed;

    // Periodically sync rooms only while foregrounded so the background service
    // isolate handles background updates without duplicate network polling.
    _roomSyncTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted || !_isAppForeground) return;
      unawaited(context.read<ChatData>().syncRoomsIfPossible());
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setNotificationTapHandler(_handleNotificationRoomTap);
      final pendingRoomId = takePendingNotificationRoomId();
      if (pendingRoomId != null) {
        _handleNotificationRoomTap(pendingRoomId);
      }
    });
  }

  bool _handleNotificationRoomTap(int roomId) {
    if (!mounted) return false;
    final chatData = context.read<ChatData>();
    if (!chatData.network.isAuthenticated) return false;

    if (chatData.activeRoomId == roomId) {
      return true;
    }

    final matching = chatData.rooms.where((r) => r['id'] == roomId);
    final roomName = matching.isEmpty
        ? null
        : matching.first['name']?.toString();

    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    navigator.pushNamed(
      '/chat',
      arguments: {
        'net': chatData.network,
        'room': roomId,
        if (roomName != null && roomName.isNotEmpty) 'roomName': roomName,
      },
    );
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isAppForeground = true;
      if (mounted) {
        final chatData = context.read<ChatData>();
        if (!chatData.isSocketConnected && chatData.hasInternet != false) {
          chatData.network.connectToServer();
        }
        unawaited(chatData.syncRoomsIfPossible());
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _isAppForeground = false;
    }
  }

  void _selectTab(int index) {
    if (_selectedIndex == index) return;
    setState(() => _selectedIndex = index);
    if (index == 0) {
      unawaited(context.read<ChatData>().syncRoomsIfPossible());
    }
  }

  @override
  void dispose() {
    setNotificationTapHandler(null);
    _roomSyncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(_titles[_selectedIndex]),
            const SizedBox(width: 10),
            const _LiveStatusBadge(),
          ],
        ),
        actions: [
          if (_selectedIndex == 0)
            IconButton(
              tooltip: 'New chat from contacts',
              onPressed: () => _selectTab(1),
              icon: const FaIcon(FontAwesomeIcons.userPlus, size: 18),
            ),
          if (_selectedIndex != 3)
            IconButton(
              tooltip: 'Settings',
              onPressed: () => _selectTab(3),
              icon: const FaIcon(FontAwesomeIcons.sliders, size: 18),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: palette.divider),
        ),
      ),
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: palette.divider)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          height: 70,
          elevation: 0,
          indicatorColor: palette.accentSoft,
          onDestinationSelected: _selectTab,
          destinations: const [
            NavigationDestination(
              icon: _AnimatedNavIcon(
                icon: FontAwesomeIcons.commentDots,
                selected: false,
              ),
              selectedIcon: _AnimatedNavIcon(
                icon: FontAwesomeIcons.comments,
                selected: true,
              ),
              label: 'Chats',
            ),
            NavigationDestination(
              icon: _AnimatedNavIcon(
                icon: FontAwesomeIcons.addressBook,
                selected: false,
              ),
              selectedIcon: _AnimatedNavIcon(
                icon: FontAwesomeIcons.bookOpen,
                selected: true,
              ),
              label: 'Contacts',
            ),
            NavigationDestination(
              icon: _AnimatedNavIcon(
                icon: FontAwesomeIcons.circleUser,
                selected: false,
              ),
              selectedIcon: _AnimatedNavIcon(
                icon: FontAwesomeIcons.userAstronaut,
                selected: true,
              ),
              label: 'Profile',
            ),
            NavigationDestination(
              icon: _AnimatedNavIcon(
                icon: FontAwesomeIcons.gear,
                selected: false,
              ),
              selectedIcon: _AnimatedNavIcon(
                icon: FontAwesomeIcons.sliders,
                selected: true,
              ),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveStatusBadge extends StatelessWidget {
  const _LiveStatusBadge();

  @override
  Widget build(BuildContext context) {
    return Selector<ChatData, ({bool? hasInternet, bool isSocketConnected})>(
      selector: (_, data) => (
        hasInternet: data.hasInternet,
        isSocketConnected: data.isSocketConnected,
      ),
      builder: (context, status, _) {
        final isOnline = status.hasInternet == true && status.isSocketConnected;
        final isOffline = status.hasInternet == false;
        final badgeColor = isOffline
            ? const Color(0xFFEF4444)
            : isOnline
            ? const Color(0xFF10B981)
            : const Color(0xFFF59E0B);

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: badgeColor,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                isOffline
                    ? 'Offline'
                    : isOnline
                    ? 'Live'
                    : 'Connecting',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: badgeColor,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AnimatedNavIcon extends StatelessWidget {
  final FaIconData icon;
  final bool selected;

  const _AnimatedNavIcon({required this.icon, required this.selected});

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: selected ? 1.12 : 1,
      duration: const Duration(milliseconds: 220),
      curve: Curves.elasticOut,
      child: FaIcon(icon, size: 19),
    );
  }
}
