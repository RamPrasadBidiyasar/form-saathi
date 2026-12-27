import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Provided at startup in main().
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('prefsProvider'));

@immutable
class AppSettings {
  const AppSettings({this.language = 'hi', this.themeMode = ThemeMode.system, this.autoDeleteDays = 7});

  final String language;
  final ThemeMode themeMode;

  /// Output files older than this are deleted at startup. 0 = never.
  final int autoDeleteDays;

  AppSettings copyWith({String? language, ThemeMode? themeMode, int? autoDeleteDays}) =>
      AppSettings(language: language ?? this.language, themeMode: themeMode ?? this.themeMode, autoDeleteDays: autoDeleteDays ?? this.autoDeleteDays);
}

class SettingsNotifier extends Notifier<AppSettings> {
  SharedPreferences get _p => ref.read(prefsProvider);

  @override
  AppSettings build() {
    final p = ref.read(prefsProvider);
    return AppSettings(
      language: p.getString('language') ?? 'hi',
      themeMode: ThemeMode.values[(p.getInt('themeMode') ?? 0).clamp(0, 2)],
      autoDeleteDays: p.getInt('autoDeleteDays') ?? 7,
    );
  }

  void setLanguage(String v) {
    _p.setString('language', v);
    state = state.copyWith(language: v);
  }

  void setThemeMode(ThemeMode v) {
    _p.setInt('themeMode', v.index);
    state = state.copyWith(themeMode: v);
  }

  void setAutoDeleteDays(int v) {
    _p.setInt('autoDeleteDays', v);
    state = state.copyWith(autoDeleteDays: v);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
