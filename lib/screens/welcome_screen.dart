import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../components/padding_button.dart';
import '../constants.dart';
import '../database/chat_data.dart';
import '../theme/app_theme.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  bool _sessionCheckStarted = false;
  late final AnimationController _animationController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 850),
      vsync: this,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    );
    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );
    _animationController.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_sessionCheckStarted) return;

    _sessionCheckStarted = true;

    _checkSavedSession();
  }

  Future<void> _checkSavedSession() async {
    final chatData = context.read<ChatData>();

    final isLoggedIn = await chatData.userLoggedIn();

    if (!mounted || !isLoggedIn) return;

    Navigator.pushReplacementNamed(context, '/chat_list');
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Scaffold(
      backgroundColor: palette.canvas,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: IconButton.filledTonal(
                  tooltip: 'Theme & Settings',
                  onPressed: () => Navigator.pushNamed(context, '/settings'),
                  style: IconButton.styleFrom(
                    backgroundColor: palette.surfaceCard,
                    foregroundColor: palette.textPrimary,
                    side: BorderSide(color: palette.border),
                  ),
                  icon: const FaIcon(FontAwesomeIcons.palette, size: 17),
                ),
              ),
              Expanded(
                child: FadeTransition(
                  opacity: _fadeAnimation,
                  child: SlideTransition(
                    position: _slideAnimation,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Hero(
                          tag: "logo",
                          child: Container(
                            width: 120,
                            height: 120,
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: palette.accentSoft,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: palette.accent.withValues(alpha: 0.3),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: palette.accent.withValues(alpha: 0.18),
                                  blurRadius: 30,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Image.asset(
                                'images/logo-lg.jpeg',
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 26),
                        Text(
                          kAppName,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.8,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Private. Instant. Yours.',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 28),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            _FeaturePill(
                              icon: FontAwesomeIcons.bolt,
                              label: 'Real-time',
                              palette: palette,
                            ),
                            _FeaturePill(
                              icon: FontAwesomeIcons.cloudArrowUp,
                              label: 'Offline queue',
                              palette: palette,
                            ),
                            _FeaturePill(
                              icon: FontAwesomeIcons.shieldHalved,
                              label: 'Private',
                              palette: palette,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              PaddingButton(
                ontap: () => Navigator.pushNamed(context, "/login"),
                text: "Log In",
              ),
              const SizedBox(height: 6),
              OutlinedButton(
                onPressed: () => Navigator.pushNamed(context, "/register"),
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.textPrimary,
                  backgroundColor: palette.surfaceCard,
                  minimumSize: const Size.fromHeight(54),
                  side: BorderSide(color: palette.accent, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'Register',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeaturePill extends StatelessWidget {
  final FaIconData icon;
  final String label;
  final AppPalette palette;

  const _FeaturePill({
    required this.icon,
    required this.label,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: palette.surfaceCard,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FaIcon(icon, size: 12, color: palette.accentStrong),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
