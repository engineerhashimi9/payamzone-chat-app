import 'dart:async';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../constants.dart';
import '../database/chat_data.dart';
import '../theme/app_theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _pulseController;
  late final AnimationController _orbitController;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<Offset> _titleSlide;
  late final Animation<double> _titleFade;
  late final Animation<double> _taglineFade;
  Timer? _navigationTimer;
  late final Future<void> _sessionCheckFuture;
  bool? _isLoggedIn;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _logoScale = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0, 0.72, curve: Curves.elasticOut),
    );
    _logoFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0, 0.42, curve: Curves.easeOut),
    );
    _titleFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.35, 0.78, curve: Curves.easeOut),
    );
    _titleSlide = Tween<Offset>(begin: const Offset(0, 0.5), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.35, 0.85, curve: Curves.easeOutCubic),
          ),
        );
    _taglineFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.62, 1, curve: Curves.easeOut),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat(reverse: true);
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    _entranceController.forward();
    _sessionCheckFuture = _checkSavedSession(context.read<ChatData>());
    _navigationTimer = Timer(const Duration(seconds: 10), _openNextPage);
  }

  Future<void> _checkSavedSession(ChatData chatData) async {
    try {
      _isLoggedIn = await chatData.userLoggedIn();
    } catch (error) {
      debugPrint('Checking saved session failed: $error');
    }
  }

  void _openNextPage() {
    if (!mounted || _navigated) return;
    _navigated = true;
    _navigationTimer?.cancel();

    if (_isLoggedIn == true) {
      Navigator.pushReplacementNamed(context, '/chat_list');
    } else {
      Navigator.pushReplacementNamed(context, '/welcome');
    }
  }

  Future<void> _skipToNextPage() async {
    if (!mounted || _navigated) return;
    if (_isLoggedIn == null) {
      await _sessionCheckFuture.timeout(
        const Duration(milliseconds: 350),
        onTimeout: () {},
      );
    }
    _openNextPage();
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _entranceController.dispose();
    _pulseController.dispose();
    _orbitController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final palette = context.palette;
    final gradientColors = palette.heroGradient;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradientColors,
                stops: const [0, 0.52, 1],
              ),
            ),
          ),
          Positioned(
            top: -size.width * 0.32,
            right: -size.width * 0.24,
            child: AnimatedBuilder(
              animation: Listenable.merge([_orbitController, _pulseController]),
              builder: (context, child) => Transform.translate(
                offset: Offset(
                  15 * _pulseController.value,
                  10 * _orbitController.value,
                ),
                child: child,
              ),
              child: _GlowOrb(
                size: size.width * 0.8,
                color: palette.isDark ? palette.accent : Colors.white,
                opacity: palette.isDark ? 0.16 : 0.22,
              ),
            ),
          ),
          Positioned(
            bottom: -size.width * 0.28,
            left: -size.width * 0.28,
            child: AnimatedBuilder(
              animation: Listenable.merge([_orbitController, _pulseController]),
              builder: (context, child) => Transform.translate(
                offset: Offset(
                  -12 * _orbitController.value,
                  -9 * _pulseController.value,
                ),
                child: child,
              ),
              child: _GlowOrb(
                size: size.width * 0.72,
                color: palette.isDark ? palette.accentSecondary : Colors.white,
                opacity: palette.isDark ? 0.12 : 0.16,
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    const Spacer(flex: 4),
                    AnimatedBuilder(
                      animation: Listenable.merge([
                        _pulseController,
                        _orbitController,
                      ]),
                      builder: (context, child) {
                        final pulse = 1 + (_pulseController.value * 0.035);
                        return SizedBox(
                          width: 248,
                          height: 248,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Transform.scale(
                                scale: 0.94 + (_pulseController.value * 0.08),
                                child: Container(
                                  width: 218,
                                  height: 218,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(
                                      alpha: palette.isDark ? 0.05 : 0.14,
                                    ),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: palette.isDark ? 0.16 : 0.42,
                                      ),
                                      width: 1.4,
                                    ),
                                  ),
                                ),
                              ),
                              Transform.rotate(
                                angle:
                                    _orbitController.value * 2 * 3.1415926535,
                                child: SizedBox(
                                  width: 230,
                                  height: 230,
                                  child: CustomPaint(
                                    painter: _OrbitPainter(
                                      dotColor: palette.accentStrong,
                                      arcColor: Colors.white.withValues(
                                        alpha: palette.isDark ? 0.35 : 0.75,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              FadeTransition(
                                opacity: _logoFade,
                                child: ScaleTransition(
                                  scale: _logoScale,
                                  child: Transform.scale(
                                    scale: pulse,
                                    child: Container(
                                      width: 156,
                                      height: 156,
                                      padding: const EdgeInsets.all(24),
                                      decoration: BoxDecoration(
                                        color: palette.isDark
                                            ? palette.surfaceElevated
                                            : Colors.white,
                                        shape: BoxShape.circle,
                                        border: palette.isDark
                                            ? Border.all(
                                                color: palette.border,
                                                width: 1.5,
                                              )
                                            : null,
                                        boxShadow: [
                                          BoxShadow(
                                            color: palette.accent.withValues(
                                              alpha: 0.28,
                                            ),
                                            blurRadius: 36,
                                            offset: const Offset(0, 16),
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
                                ),
                              ),
                              Positioned(
                                top: 28,
                                right: 24,
                                child: _Sparkle(
                                  pulse: _pulseController,
                                  size: 15,
                                  color: palette.isDark
                                      ? palette.accent
                                      : Colors.white,
                                ),
                              ),
                              Positioned(
                                bottom: 34,
                                left: 18,
                                child: _Sparkle(
                                  pulse: ReverseAnimation(_pulseController),
                                  size: 10,
                                  color: palette.isDark
                                      ? palette.accentSecondary
                                      : Colors.white,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 30),
                    FadeTransition(
                      opacity: _titleFade,
                      child: SlideTransition(
                        position: _titleSlide,
                        child: AnimatedBuilder(
                          animation: _pulseController,
                          builder: (context, child) => Text(
                            kAppName,
                            style: TextStyle(
                              color: palette.isDark
                                  ? Colors.white
                                  : Color.lerp(
                                      const Color(0xFF0F172A),
                                      palette.accentStrong,
                                      _pulseController.value * 0.35,
                                    ),
                              fontSize: 48 + (_pulseController.value * 1.2),
                              fontWeight: FontWeight.w900,
                              letterSpacing:
                                  3.5 + (_pulseController.value * 0.3),
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FadeTransition(
                      opacity: _taglineFade,
                      child: Text(
                        kAppTagline,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: palette.isDark
                              ? palette.textSecondary
                              : const Color(0xFF1E3A5F),
                          fontSize: 16.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.25,
                        ),
                      ),
                    ),
                    const Spacer(flex: 3),
                    FadeTransition(
                      opacity: _taglineFade,
                      child: Column(
                        children: [
                          _AnimatedAuthorBadge(
                            pulse: _pulseController,
                            palette: palette,
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            width: 124,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: LinearProgressIndicator(
                                minHeight: 4,
                                backgroundColor: Colors.white.withValues(
                                  alpha: palette.isDark ? 0.16 : 0.45,
                                ),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  palette.isDark
                                      ? palette.accent
                                      : palette.accentStrong,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: _skipToNextPage,
                            style: TextButton.styleFrom(
                              foregroundColor: palette.isDark
                                  ? Colors.white.withValues(alpha: 0.85)
                                  : const Color(0xFF1E3A5F),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            child: const Text(
                              'CRAFTED FOR REAL MOMENTS  ·  SKIP →',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double size;
  final Color color;
  final double opacity;

  const _GlowOrb({
    required this.size,
    required this.color,
    required this.opacity,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withValues(alpha: opacity),
            color.withValues(alpha: 0),
          ],
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  final Color dotColor;
  final Color arcColor;

  const _OrbitPainter({required this.dotColor, required this.arcColor});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..color = arcColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -0.5, 0.95, false, paint);

    final dotPaint = Paint()..color = dotColor;
    canvas.drawCircle(Offset(size.width / 2, 4), 4.5, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor || oldDelegate.arcColor != arcColor;
}

class _AnimatedAuthorBadge extends StatelessWidget {
  final Animation<double> pulse;
  final AppPalette palette;

  const _AnimatedAuthorBadge({required this.pulse, required this.palette});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulse,
      builder: (context, child) {
        final scale = 1.0 + (pulse.value * 0.06);
        return Container(
          padding: const EdgeInsets.fromLTRB(7, 6, 14, 6),
          decoration: BoxDecoration(
            color: palette.isDark
                ? palette.surfaceElevated.withValues(alpha: 0.78)
                : Colors.white.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: palette.accent.withValues(alpha: 0.35 + pulse.value * 0.3),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: palette.accent.withValues(
                  alpha: 0.14 + (pulse.value * 0.12),
                ),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.scale(
                scale: scale,
                child: Container(
                  width: 32,
                  height: 32,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [palette.sentBubbleStart, palette.sentBubbleEnd],
                    ),
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'images/author-avatar.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'developed by hashimi',
                style: TextStyle(
                  color: palette.isDark
                      ? Colors.white
                      : const Color(0xFF0F172A),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Sparkle extends StatelessWidget {
  final Animation<double> pulse;
  final double size;
  final Color color;

  const _Sparkle({
    required this.pulse,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: pulse,
      child: FaIcon(
        FontAwesomeIcons.wandMagicSparkles,
        size: size,
        color: color,
      ),
    );
  }
}
