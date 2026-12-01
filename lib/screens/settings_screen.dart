import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../components/about_author_card.dart';
import '../constants.dart';
import '../database/chat_data.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import '../utils/auth_actions.dart';

class SettingsScreen extends StatelessWidget {
  final bool showAppBar;

  const SettingsScreen({super.key, this.showAppBar = true});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final themeController = context.watch<ThemeController>();
    final isAuthenticated = context.select<ChatData, bool>(
      (data) => data.network.isAuthenticated,
    );
    final activeMode = themeController.themeMode;
    final activeColorId = themeController.colorThemeId;

    return Scaffold(
      appBar: showAppBar
          ? AppBar(
              leading: IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.pop(context),
                icon: const FaIcon(FontAwesomeIcons.arrowLeft, size: 18),
              ),
              title: const Text('Settings'),
            )
          : null,
      body: SafeArea(
        top: showAppBar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
          children: [
            _LiveThemePreview(palette: palette),
            const SizedBox(height: 24),
            _SectionHeader(
              title: 'Appearance',
              subtitle: 'Choose between light, dark, or system default',
              palette: palette,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _ModeOptionCard(
                    label: 'Light',
                    icon: FontAwesomeIcons.sun,
                    selected: activeMode == ThemeMode.light,
                    palette: palette,
                    onTap: () => themeController.setThemeMode(ThemeMode.light),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ModeOptionCard(
                    label: 'Dark',
                    icon: FontAwesomeIcons.moon,
                    selected: activeMode == ThemeMode.dark,
                    palette: palette,
                    onTap: () => themeController.setThemeMode(ThemeMode.dark),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ModeOptionCard(
                    label: 'System',
                    icon: FontAwesomeIcons.mobileScreen,
                    selected: activeMode == ThemeMode.system,
                    palette: palette,
                    onTap: () => themeController.setThemeMode(ThemeMode.system),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            _SectionHeader(
              title: 'Color Theme',
              subtitle: 'Personalize bubbles, buttons, and accents',
              palette: palette,
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 2.15,
              ),
              itemCount: AppColorPreset.presets.length,
              itemBuilder: (context, index) {
                final preset = AppColorPreset.presets[index];
                final isSelected = preset.id == activeColorId;
                return _ColorPresetCard(
                  preset: preset,
                  selected: isSelected,
                  palette: palette,
                  onTap: () => themeController.setColorTheme(preset.id),
                );
              },
            ),
            const SizedBox(height: 26),
            _SectionHeader(
              title: 'About',
              subtitle: 'Application & developer info',
              palette: palette,
            ),
            const SizedBox(height: 12),
            Material(
              color: palette.surfaceCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: palette.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                onTap: () => showAboutPayamzoneSheet(context),
                leading: CircleAvatar(
                  backgroundColor: palette.accentSoft,
                  foregroundColor: palette.accentStrong,
                  child: const FaIcon(FontAwesomeIcons.circleInfo, size: 17),
                ),
                title: Text(
                  'About $kAppName',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  'v1.0.0 · developed by hashimi',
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
            ),
            if (isAuthenticated) ...[
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () => confirmAndLogout(context),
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
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final AppPalette palette;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(color: palette.textSecondary, fontSize: 13),
        ),
      ],
    );
  }
}

class _LiveThemePreview extends StatelessWidget {
  final AppPalette palette;

  const _LiveThemePreview({required this.palette});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surfaceCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: palette.isDark ? 0.25 : 0.05),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [palette.sentBubbleStart, palette.sentBubbleEnd],
                  ),
                ),
                child: const Center(
                  child: Text(
                    'P',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Live Preview',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'See how $kAppName chats look right now',
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  palette.isDark ? 'Dark' : 'Light',
                  style: TextStyle(
                    color: palette.accentStrong,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.canvas,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: palette.receivedBubble,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        topRight: Radius.circular(16),
                        bottomRight: Radius.circular(16),
                        bottomLeft: Radius.circular(5),
                      ),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      'Hey! Loving the new look ✨',
                      style: TextStyle(
                        color: palette.receivedBubbleText,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          palette.sentBubbleStart,
                          palette.sentBubbleEnd,
                        ],
                      ),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        topRight: Radius.circular(16),
                        bottomLeft: Radius.circular(16),
                        bottomRight: Radius.circular(5),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Super crisp in $kAppName!',
                          style: TextStyle(
                            color: palette.sentBubbleText,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.done_all_rounded,
                          size: 15,
                          color: palette.sentBubbleText.withValues(alpha: 0.9),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeOptionCard extends StatelessWidget {
  final String label;
  final FaIconData icon;
  final bool selected;
  final AppPalette palette;
  final VoidCallback onTap;

  const _ModeOptionCard({
    required this.label,
    required this.icon,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? palette.accentSoft : palette.surfaceCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? palette.accent : palette.border,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            children: [
              FaIcon(
                icon,
                size: 20,
                color: selected ? palette.accentStrong : palette.textSecondary,
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  color: selected ? palette.accentStrong : palette.textPrimary,
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColorPresetCard extends StatelessWidget {
  final AppColorPreset preset;
  final bool selected;
  final AppPalette palette;
  final VoidCallback onTap;

  const _ColorPresetCard({
    required this.preset,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? palette.accentSoft : palette.surfaceCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? preset.primary : palette.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [preset.primary, preset.secondary],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: preset.primary.withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 18,
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      preset.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
