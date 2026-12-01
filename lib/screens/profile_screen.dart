import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../database/chat_data.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';

class ProfileScreen extends StatelessWidget {
  final VoidCallback? onOpenSettings;

  const ProfileScreen({super.key, this.onOpenSettings});

  Future<void> _logout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again to continue.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    await context.read<ChatData>().logout();

    if (!context.mounted) return;

    Navigator.pushNamedAndRemoveUntil(context, '/welcome', (route) => false);
  }

  void _showInfoDialog(
    BuildContext context, {
    required String title,
    required String body,
  }) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final profileSnapshot = context.select<
      ChatData,
      ({String? name, String? email, int roomCount, int contactCount})
    >(
      (data) => (
        name: data.user['name']?.toString().trim(),
        email: data.user['email']?.toString().trim(),
        roomCount: data.roomCount,
        contactCount: data.contactCount,
      ),
    );
    final themeController = context.watch<ThemeController>();
    final name = profileSnapshot.name;
    final email = profileSnapshot.email;
    final displayName = name == null || name.isEmpty ? 'Kairo User' : name;
    final initial = displayName.isEmpty ? '?' : displayName[0].toUpperCase();

    final modeLabel = switch (themeController.themeMode) {
      ThemeMode.light => 'Light',
      ThemeMode.dark => 'Dark',
      ThemeMode.system => 'System',
    };

    return Container(
      color: palette.canvas,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
            decoration: BoxDecoration(
              color: palette.surfaceCard,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: palette.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: palette.isDark ? 0.25 : 0.05,
                  ),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  width: 98,
                  height: 98,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [palette.sentBubbleStart, palette.sentBubbleEnd],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: palette.accent.withValues(alpha: 0.3),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  displayName,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  email == null || email.isEmpty ? 'No email available' : email,
                  style: TextStyle(color: palette.textSecondary, fontSize: 14),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _StatBox(
                        label: 'Chats',
                        value: profileSnapshot.roomCount.toString(),
                        palette: palette,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatBox(
                        label: 'Contacts',
                        value: profileSnapshot.contactCount.toString(),
                        palette: palette,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Material(
            color: palette.surfaceCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: palette.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  onTap:
                      onOpenSettings ??
                      () => Navigator.pushNamed(context, '/settings'),
                  leading: CircleAvatar(
                    backgroundColor: palette.accentSoft,
                    foregroundColor: palette.accentStrong,
                    child: const FaIcon(FontAwesomeIcons.palette, size: 17),
                  ),
                  title: Text(
                    'Appearance & Theme',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '$modeLabel · ${themeController.activePreset.name}',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                  trailing: FaIcon(
                    FontAwesomeIcons.chevronRight,
                    size: 13,
                    color: palette.textSecondary,
                  ),
                ),
                Divider(height: 1, indent: 72, color: palette.divider),
                ListTile(
                  onTap: () => _showInfoDialog(
                    context,
                    title: 'Notifications',
                    body:
                        'Real-time message delivery is active while connected to the Kairo server. Offline messages queue automatically and send once reconnected.',
                  ),
                  leading: CircleAvatar(
                    backgroundColor: palette.accentSoft,
                    foregroundColor: palette.accentStrong,
                    child: const FaIcon(FontAwesomeIcons.bell, size: 17),
                  ),
                  title: Text(
                    'Notifications',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: FaIcon(
                    FontAwesomeIcons.chevronRight,
                    size: 13,
                    color: palette.textSecondary,
                  ),
                ),
                Divider(height: 1, indent: 72, color: palette.divider),
                ListTile(
                  onTap: () => _showInfoDialog(
                    context,
                    title: 'Privacy & Security',
                    body:
                        'Your session tokens are stored in encrypted platform storage, and local chat history is cleared automatically when you log out.',
                  ),
                  leading: CircleAvatar(
                    backgroundColor: palette.accentSoft,
                    foregroundColor: palette.accentStrong,
                    child: const FaIcon(FontAwesomeIcons.shieldHalved, size: 17),
                  ),
                  title: Text(
                    'Privacy',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: FaIcon(
                    FontAwesomeIcons.chevronRight,
                    size: 13,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: () => _logout(context),
            icon: const FaIcon(FontAwesomeIcons.rightFromBracket, size: 16),
            label: const Text('Log out'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFEF4444),
              backgroundColor: palette.surfaceCard,
              minimumSize: const Size.fromHeight(54),
              side: BorderSide(
                color: const Color(0xFFEF4444).withValues(alpha: 0.45),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final String label;
  final String value;
  final AppPalette palette;

  const _StatBox({
    required this.label,
    required this.value,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: BoxDecoration(
        color: palette.canvas,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: palette.accentStrong,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
