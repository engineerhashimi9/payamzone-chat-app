import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Circular gradient avatar displaying the first character of [name].
class GradientAvatar extends StatelessWidget {
  final String name;
  final double size;
  final double fontSize;
  final List<BoxShadow>? boxShadow;

  const GradientAvatar({
    super.key,
    required this.name,
    this.size = 48,
    this.fontSize = 19,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.sentBubbleStart, palette.sentBubbleEnd],
        ),
        boxShadow: boxShadow,
      ),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
