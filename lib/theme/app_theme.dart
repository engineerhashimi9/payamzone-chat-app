import 'package:flutter/material.dart';

enum AppColorThemeId { azure, emerald, violet, amber, rose, indigo }

class AppColorPreset {
  final AppColorThemeId id;
  final String name;
  final String subtitle;
  final Color primary;
  final Color secondary;
  final Color lightSoft;
  final Color lightStrong;
  final Color darkBubbleStart;
  final Color darkBubbleEnd;

  const AppColorPreset({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.primary,
    required this.secondary,
    required this.lightSoft,
    required this.lightStrong,
    required this.darkBubbleStart,
    required this.darkBubbleEnd,
  });

  static const List<AppColorPreset> presets = [
    AppColorPreset(
      id: AppColorThemeId.azure,
      name: 'Azure Pulse',
      subtitle: 'Crisp electric sky',
      primary: Color(0xFF0EA5E9),
      secondary: Color(0xFF38BDF8),
      lightSoft: Color(0xFFE0F2FE),
      lightStrong: Color(0xFF0369A1),
      darkBubbleStart: Color(0xFF0284C7),
      darkBubbleEnd: Color(0xFF0369A1),
    ),
    AppColorPreset(
      id: AppColorThemeId.emerald,
      name: 'Emerald Mint',
      subtitle: 'Fresh kinetic green',
      primary: Color(0xFF10B981),
      secondary: Color(0xFF34D399),
      lightSoft: Color(0xFFD1FAE5),
      lightStrong: Color(0xFF047857),
      darkBubbleStart: Color(0xFF059669),
      darkBubbleEnd: Color(0xFF047857),
    ),
    AppColorPreset(
      id: AppColorThemeId.violet,
      name: 'Royal Violet',
      subtitle: 'Sleek amethyst glow',
      primary: Color(0xFF8B5CF6),
      secondary: Color(0xFFA78BFA),
      lightSoft: Color(0xFFEDE9FE),
      lightStrong: Color(0xFF6D28D9),
      darkBubbleStart: Color(0xFF7C3AED),
      darkBubbleEnd: Color(0xFF5B21B6),
    ),
    AppColorPreset(
      id: AppColorThemeId.amber,
      name: 'Sunset Amber',
      subtitle: 'Warm sunlit coral',
      primary: Color(0xFFF97316),
      secondary: Color(0xFFFB923C),
      lightSoft: Color(0xFFFFEDD5),
      lightStrong: Color(0xFFC2410C),
      darkBubbleStart: Color(0xFFEA580C),
      darkBubbleEnd: Color(0xFFC2410C),
    ),
    AppColorPreset(
      id: AppColorThemeId.rose,
      name: 'Crimson Rose',
      subtitle: 'Vibrant ruby bloom',
      primary: Color(0xFFF43F5E),
      secondary: Color(0xFFFB7185),
      lightSoft: Color(0xFFFFE4E6),
      lightStrong: Color(0xFFBE123C),
      darkBubbleStart: Color(0xFFE11D48),
      darkBubbleEnd: Color(0xFF9F1239),
    ),
    AppColorPreset(
      id: AppColorThemeId.indigo,
      name: 'Cobalt Indigo',
      subtitle: 'Deep midnight blue',
      primary: Color(0xFF6366F1),
      secondary: Color(0xFF818CF8),
      lightSoft: Color(0xFFE0E7FF),
      lightStrong: Color(0xFF4338CA),
      darkBubbleStart: Color(0xFF4F46E5),
      darkBubbleEnd: Color(0xFF3730A3),
    ),
  ];

  static AppColorPreset byId(AppColorThemeId id) {
    return presets.firstWhere(
      (preset) => preset.id == id,
      orElse: () => presets.first,
    );
  }
}

class AppPalette extends ThemeExtension<AppPalette> {
  final Color accent;
  final Color accentSecondary;
  final Color accentSoft;
  final Color accentStrong;
  final Color canvas;
  final Color surfaceCard;
  final Color surfaceElevated;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color sentBubbleStart;
  final Color sentBubbleEnd;
  final Color sentBubbleText;
  final Color receivedBubble;
  final Color receivedBubbleText;
  final Color divider;
  final List<Color> heroGradient;
  final bool isDark;

  const AppPalette({
    required this.accent,
    required this.accentSecondary,
    required this.accentSoft,
    required this.accentStrong,
    required this.canvas,
    required this.surfaceCard,
    required this.surfaceElevated,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.sentBubbleStart,
    required this.sentBubbleEnd,
    required this.sentBubbleText,
    required this.receivedBubble,
    required this.receivedBubbleText,
    required this.divider,
    required this.heroGradient,
    required this.isDark,
  });

  @override
  AppPalette copyWith({
    Color? accent,
    Color? accentSecondary,
    Color? accentSoft,
    Color? accentStrong,
    Color? canvas,
    Color? surfaceCard,
    Color? surfaceElevated,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? sentBubbleStart,
    Color? sentBubbleEnd,
    Color? sentBubbleText,
    Color? receivedBubble,
    Color? receivedBubbleText,
    Color? divider,
    List<Color>? heroGradient,
    bool? isDark,
  }) {
    return AppPalette(
      accent: accent ?? this.accent,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      accentSoft: accentSoft ?? this.accentSoft,
      accentStrong: accentStrong ?? this.accentStrong,
      canvas: canvas ?? this.canvas,
      surfaceCard: surfaceCard ?? this.surfaceCard,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      sentBubbleStart: sentBubbleStart ?? this.sentBubbleStart,
      sentBubbleEnd: sentBubbleEnd ?? this.sentBubbleEnd,
      sentBubbleText: sentBubbleText ?? this.sentBubbleText,
      receivedBubble: receivedBubble ?? this.receivedBubble,
      receivedBubbleText: receivedBubbleText ?? this.receivedBubbleText,
      divider: divider ?? this.divider,
      heroGradient: heroGradient ?? this.heroGradient,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      accent: Color.lerp(accent, other.accent, t)!,
      accentSecondary: Color.lerp(accentSecondary, other.accentSecondary, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accentStrong: Color.lerp(accentStrong, other.accentStrong, t)!,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surfaceCard: Color.lerp(surfaceCard, other.surfaceCard, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      sentBubbleStart: Color.lerp(sentBubbleStart, other.sentBubbleStart, t)!,
      sentBubbleEnd: Color.lerp(sentBubbleEnd, other.sentBubbleEnd, t)!,
      sentBubbleText: Color.lerp(sentBubbleText, other.sentBubbleText, t)!,
      receivedBubble: Color.lerp(receivedBubble, other.receivedBubble, t)!,
      receivedBubbleText: Color.lerp(
        receivedBubbleText,
        other.receivedBubbleText,
        t,
      )!,
      divider: Color.lerp(divider, other.divider, t)!,
      heroGradient: [
        for (var i = 0; i < heroGradient.length; i++)
          Color.lerp(heroGradient[i], other.heroGradient[i], t)!,
      ],
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

extension AppThemeContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ??
      AppTheme.paletteFor(AppColorThemeId.azure, Brightness.light);
}

class AppTheme {
  static AppPalette paletteFor(
    AppColorThemeId colorThemeId,
    Brightness brightness,
  ) {
    final preset = AppColorPreset.byId(colorThemeId);
    final isDark = brightness == Brightness.dark;

    if (isDark) {
      return AppPalette(
        accent: preset.secondary,
        accentSecondary: preset.primary,
        accentSoft: preset.primary.withValues(alpha: 0.18),
        accentStrong: preset.secondary,
        canvas: const Color(0xFF0B1120),
        surfaceCard: const Color(0xFF131C2E),
        surfaceElevated: const Color(0xFF182338),
        border: const Color(0xFF24324B),
        textPrimary: const Color(0xFFF1F5F9),
        textSecondary: const Color(0xFF94A3B8),
        sentBubbleStart: preset.darkBubbleStart,
        sentBubbleEnd: preset.darkBubbleEnd,
        sentBubbleText: Colors.white,
        receivedBubble: const Color(0xFF192438),
        receivedBubbleText: const Color(0xFFE2E8F0),
        divider: const Color(0xFF1F2B40),
        heroGradient: [
          const Color(0xFF090F1D),
          Color.lerp(const Color(0xFF0F172A), preset.primary, 0.28)!,
          Color.lerp(const Color(0xFF131C2E), preset.secondary, 0.22)!,
        ],
        isDark: true,
      );
    }

    return AppPalette(
      accent: preset.primary,
      accentSecondary: preset.secondary,
      accentSoft: preset.lightSoft,
      accentStrong: preset.lightStrong,
      canvas: const Color(0xFFF4F7FB),
      surfaceCard: Colors.white,
      surfaceElevated: Colors.white,
      border: const Color(0xFFE2E8F0),
      textPrimary: const Color(0xFF0F172A),
      textSecondary: const Color(0xFF64748B),
      sentBubbleStart: preset.primary,
      sentBubbleEnd: Color.lerp(preset.primary, preset.lightStrong, 0.35)!,
      sentBubbleText: Colors.white,
      receivedBubble: Colors.white,
      receivedBubbleText: const Color(0xFF0F172A),
      divider: const Color(0xFFE8EEF5),
      heroGradient: [
        preset.primary,
        preset.secondary,
        Color.lerp(preset.lightSoft, Colors.white, 0.45)!,
      ],
      isDark: false,
    );
  }

  static ThemeData build({
    required AppColorThemeId colorThemeId,
    required Brightness brightness,
  }) {
    final palette = paletteFor(colorThemeId, brightness);
    final isDark = brightness == Brightness.dark;

    final colorScheme = ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: brightness,
      primary: palette.accent,
      secondary: palette.accentSecondary,
      surface: palette.surfaceCard,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.canvas,
      extensions: [palette],
    );

    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: palette.surfaceElevated,
        foregroundColor: palette.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: palette.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: palette.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: palette.surfaceCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceCard,
        hintStyle: TextStyle(color: palette.textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: palette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: palette.accent, width: 1.8),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.textPrimary,
          minimumSize: const Size.fromHeight(54),
          side: BorderSide(color: palette.border, width: 1.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        indicatorColor: palette.accentSoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? palette.accentStrong : palette.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? palette.accentStrong : palette.textSecondary,
          );
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surfaceCard,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark
            ? const Color(0xFF1E293B)
            : const Color(0xFF0F172A),
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dividerTheme: DividerThemeData(
        color: palette.divider,
        thickness: 1,
      ),
    );
  }

  static ThemeData get light =>
      build(colorThemeId: AppColorThemeId.azure, brightness: Brightness.light);

  static ThemeData get dark =>
      build(colorThemeId: AppColorThemeId.azure, brightness: Brightness.dark);
}
