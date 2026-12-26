import 'package:flutter/material.dart';
import 'package:klockerapp/utils/custom_theme/theme_mode_controller.dart';

/// Labels and icons for the three choices, kept in one place so the menu
/// row, the sheet and the settings screen always say the same thing.
extension ThemeModeLabel on ThemeMode {
  String get label => switch (this) {
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
    ThemeMode.system => 'Match device',
  };

  String get description => switch (this) {
    ThemeMode.light => 'Always use the light theme',
    ThemeMode.dark => 'Always use the dark theme',
    ThemeMode.system => "Follow this phone's or computer's setting",
  };

  IconData get icon => switch (this) {
    ThemeMode.light => Icons.light_mode_outlined,
    ThemeMode.dark => Icons.dark_mode_outlined,
    ThemeMode.system => Icons.brightness_auto_outlined,
  };
}

/// The three theme options as a list. Tapping one applies it straight away
/// and saves it on this device.
class ThemeModeOptions extends StatelessWidget {
  const ThemeModeOptions({super.key, this.onSelected});

  /// Called after a choice is applied, e.g. to close a sheet.
  final VoidCallback? onSelected;

  static const _order = [ThemeMode.light, ThemeMode.dark, ThemeMode.system];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeModeController.mode,
      builder: (context, current, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final mode in _order)
            ListTile(
              leading: Icon(mode.icon),
              title: Text(mode.label),
              subtitle: Text(mode.description),
              selected: mode == current,
              selectedColor: scheme.primary,
              trailing: mode == current
                  ? Icon(Icons.check_circle, color: scheme.primary)
                  : null,
              onTap: () {
                ThemeModeController.set(mode);
                onSelected?.call();
              },
            ),
        ],
      ),
    );
  }
}

/// Bottom sheet with the three options.
Future<void> showThemeModeSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
            child: Text(
              'Theme',
              style: Theme.of(sheetContext).textTheme.titleMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              'Saved on this device only.',
              style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          ThemeModeOptions(onSelected: () => Navigator.pop(sheetContext)),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}
