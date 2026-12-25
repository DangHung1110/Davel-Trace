import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists Light (Sand / Tone A) and Dark (Bay / Tone B) theme mode.
class ThemeController extends ChangeNotifier {
  ThemeController({ThemeMode initialMode = ThemeMode.light})
      : _mode = initialMode;

  static const _prefKey = 'davel_mvp3_theme_mode';

  ThemeMode _mode;
  ThemeMode get mode => _mode;
  bool get isDark => _mode == ThemeMode.dark;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'dark') {
        _mode = ThemeMode.dark;
        notifyListeners();
      } else if (saved == 'light') {
        _mode = ThemeMode.light;
        notifyListeners();
      }
    } catch (_) {
      // Fall back to default light mode when storage is unavailable.
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, mode == ThemeMode.dark ? 'dark' : 'light');
    } catch (_) {
      // Ignore persistence error in test/restricted environments.
    }
  }

  Future<void> toggle() => setMode(isDark ? ThemeMode.light : ThemeMode.dark);
}

class ThemeControllerScope extends InheritedNotifier<ThemeController> {
  const ThemeControllerScope({
    super.key,
    required ThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static ThemeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThemeControllerScope>()?.notifier;
}
