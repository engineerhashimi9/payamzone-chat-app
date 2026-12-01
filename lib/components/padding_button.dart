import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class PaddingButton extends StatelessWidget {
  final VoidCallback ontap;
  final String text;
  final Color? color;

  const PaddingButton({
    super.key,
    required this.ontap,
    required this.text,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final startColor = color ?? palette.sentBubbleStart;
    final endColor = color == null
        ? palette.sentBubbleEnd
        : Color.lerp(color, Colors.black, 0.14)!;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [startColor, endColor],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: startColor.withValues(alpha: palette.isDark ? 0.25 : 0.3),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: ontap,
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 54,
              child: Center(
                child: Text(
                  text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
