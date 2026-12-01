import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:modal_progress_hud_nsn/modal_progress_hud_nsn.dart';

import '../theme/app_theme.dart';

/// Shared responsive card scaffold for authentication screens.
class AuthFormScaffold extends StatelessWidget {
  final bool isLoading;
  final FaIconData icon;
  final String? heroTag;
  final String title;
  final String subtitle;
  final List<Widget> formChildren;

  const AuthFormScaffold({
    super.key,
    required this.isLoading,
    required this.icon,
    this.heroTag,
    required this.title,
    required this.subtitle,
    required this.formChildren,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    final avatar = Container(
      width: 84,
      height: 84,
      decoration: BoxDecoration(
        color: palette.accentSoft,
        shape: BoxShape.circle,
        border: Border.all(color: palette.accent.withValues(alpha: 0.3)),
      ),
      child: Center(child: FaIcon(icon, size: 36, color: palette.accentStrong)),
    );

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.pop(context),
          icon: const FaIcon(FontAwesomeIcons.arrowLeft, size: 18),
        ),
      ),
      body: ModalProgressHUD(
        inAsyncCall: isLoading,
        child: SafeArea(
          top: false,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: heroTag == null
                          ? avatar
                          : Hero(tag: heroTag!, child: avatar),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 30),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: palette.surfaceCard,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: palette.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: palette.isDark ? 0.25 : 0.04,
                            ),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: formChildren,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
