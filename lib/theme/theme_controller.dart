import 'dart:async';

import 'package:flutter/material.dart';

import '../database/chat_store.dart';
import 'app_theme.dart';

class ThemeController extends ChangeNotifier {
  static const String _themeModeKey = 'theme_mode';
  static const String _colorThemeKey = 'color_theme';

  final ChatStore _store;

  ThemeMode _themeMode = ThemeMode.system;
  AppColorThemeId _colorThemeId = AppColorThemeId.azure;
  ThemeData? _cachedLightTheme;
  ThemeData? _cachedDarkTheme;
  bool _disposed = false;
  int _themeModeRevision = 0;
  int _colorThemeRevision = 0;
  Future<void>? _loadInFlight;

  ThemeController({ChatStore? store})
    : _store = store ?? ChatDatabase.instance {
    unawaited(load());
  }

  ThemeMode get themeMode => _themeMode;
  AppColorThemeId get colorThemeId => _colorThemeId;
  AppColorPreset get activePreset => AppColorPreset.byId(_colorThemeId);

  ThemeData get lightTheme => _cachedLightTheme ??= AppTheme.build(
    colorThemeId: _colorThemeId,
    brightness: Brightness.light,
  );

  ThemeData get darkTheme => _cachedDarkTheme ??= AppTheme.build(
    colorThemeId: _colorThemeId,
    brightness: Brightness.dark,
  );

  void _invalidateThemeCache() {
    _cachedLightTheme = null;
    _cachedDarkTheme = null;
  }

  Future<void> load() {
    final existing = _loadInFlight;
    if (existing != null) return existing;

    final future = _performLoad();
    _loadInFlight = future;
    return future.whenComplete(() {
      if (identical(_loadInFlight, future)) {
        _loadInFlight = null;
      }
    });
  }

  Future<void> _performLoad() async {
    final modeRevision = _themeModeRevision;
    final colorRevision = _colorThemeRevision;
    try {
      final savedMode = await _store.getSetting(_themeModeKey);
      final savedColor = await _store.getSetting(_colorThemeKey);

      final loadedMode = _parseThemeMode(savedMode);
      final loadedColor = _parseColorTheme(savedColor);

      if (_disposed) return;

      final changed =
          (modeRevision == _themeModeRevision && loadedMode != _themeMode) ||
          (colorRevision == _colorThemeRevision &&
              loadedColor != _colorThemeId);
      if (modeRevision == _themeModeRevision) _themeMode = loadedMode;
      if (colorRevision == _colorThemeRevision) {
        if (_colorThemeId != loadedColor) {
          _invalidateThemeCache();
        }
        _colorThemeId = loadedColor;
      }

      if (changed) {
        notifyListeners();
      }
    } catch (error) {
      debugPrint('Loading theme preferences failed: $error');
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeModeRevision++;
    _themeMode = mode;
    notifyListeners();

    try {
      await _store.setSetting(_themeModeKey, mode.name);
    } catch (error) {
      debugPrint('Saving theme mode failed: $error');
    }
  }

  Future<void> setColorTheme(AppColorThemeId id) async {
    if (_colorThemeId == id) return;
    _colorThemeRevision++;
    _colorThemeId = id;
    _invalidateThemeCache();
    notifyListeners();

    try {
      await _store.setSetting(_colorThemeKey, id.name);
    } catch (error) {
      debugPrint('Saving color theme failed: $error');
    }
  }

  ThemeMode _parseThemeMode(String? raw) {
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == raw,
      orElse: () => ThemeMode.system,
    );
  }

  AppColorThemeId _parseColorTheme(String? raw) {
    return AppColorThemeId.values.firstWhere(
      (id) => id.name == raw,
      orElse: () => AppColorThemeId.azure,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
