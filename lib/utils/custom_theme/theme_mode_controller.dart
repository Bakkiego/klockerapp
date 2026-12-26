import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's Light / Dark / Match device choice, remembered on this device.
///
/// Stored in SharedPreferences (localStorage on web), so it survives
/// restarts and sign-out, but it belongs to the phone or browser, not the
/// account: signing in somewhere else starts on "Match device" again.
class ThemeModeController {
  ThemeModeController._();

  static const _prefsKey = 'klocker.theme_mode';

  /// What `MaterialApp.themeMode` listens to. Starts on "Match device",
  /// which is what every install used before this setting existed.
  static final ValueNotifier<ThemeMode> mode = ValueNotifier(ThemeMode.system);

  /// Read the saved choice. Await it before `runApp` so the first frame is
  /// already in the right theme instead of flashing the other one.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      mode.value = _decode(prefs.getString(_prefsKey));
    } catch (e) {
      // A storage failure must never block launch: stay on Match device.
      debugPrint('Theme preference unavailable: $e');
    }
  }

  /// Apply at once, then save for next launch.
  static Future<void> set(ThemeMode value) async {
    mode.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, value.name);
    } catch (e) {
      debugPrint('Could not save theme preference: $e');
    }
  }

  static ThemeMode _decode(String? raw) => ThemeMode.values.firstWhere(
    (m) => m.name == raw,
    orElse: () => ThemeMode.system,
  );
}
