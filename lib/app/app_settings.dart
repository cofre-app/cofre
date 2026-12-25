import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A browser the user allowed to ask for logins. [id] is a hash of the secret
/// its extension made up, so this list alone can't be used to get in.
class AllowedBrowser {
  AllowedBrowser(this.id, this.name, this.since);
  final String id;
  final String name;
  final DateTime since;
}

/// Settings for this app on this computer (not stored in the vault).
class AppSettings extends ChangeNotifier {
  AppSettings(this._prefs);

  final SharedPreferences _prefs;

  static const _clipboardKey = 'clipboardSeconds';
  static const _lockKey = 'autoLockMinutes';
  static const _systemLockKey = 'lockWithWindows';
  static const _languageKey = 'language';
  static const _browsersKey = 'browsers';

  static const defaultClipboardSeconds = 12;
  static const defaultAutoLockMinutes = 5;

  static const clipboardChoices = [5, 10, 12, 15, 20, 30, 45, 60, 90];
  static const autoLockChoices = [1, 2, 3, 5, 10, 15, 30, 60];

  int get clipboardSeconds => _prefs.getInt(_clipboardKey) ?? defaultClipboardSeconds;
  int get autoLockMinutes => _prefs.getInt(_lockKey) ?? defaultAutoLockMinutes;

  /// Lock the vault when Windows locks, switches user or goes to sleep.
  bool get lockWithWindows => _prefs.getBool(_systemLockKey) ?? true;

  /// 'en' or 'es', or null to follow Windows.
  String? get languageCode => _prefs.getString(_languageKey);
  Locale? get locale => languageCode == null ? null : Locale(languageCode!);

  Future<void> setLanguageCode(String? code) async {
    if (code == null) {
      await _prefs.remove(_languageKey);
    } else {
      await _prefs.setString(_languageKey, code);
    }
    notifyListeners();
  }

  List<AllowedBrowser> get browsers {
    final result = <AllowedBrowser>[];
    for (final text in _prefs.getStringList(_browsersKey) ?? const <String>[]) {
      try {
        final m = jsonDecode(text) as Map<String, dynamic>;
        result.add(AllowedBrowser(m['id'] as String, m['name'] as String, DateTime.parse(m['since'] as String)));
      } catch (_) {
        // A damaged line only means that browser has to be allowed again.
      }
    }
    return result;
  }

  Future<void> allowBrowser(AllowedBrowser browser) => _setBrowsers([...browsers, browser]);

  Future<void> removeBrowser(String id) => _setBrowsers(browsers.where((b) => b.id != id));

  Future<void> _setBrowsers(Iterable<AllowedBrowser> list) async {
    await _prefs.setStringList(_browsersKey, [
      for (final b in list) jsonEncode({'id': b.id, 'name': b.name, 'since': b.since.toIso8601String()}),
    ]);
    notifyListeners();
  }

  Duration get clipboardClearAfter => Duration(seconds: clipboardSeconds);
  Duration get autoLockAfter => Duration(minutes: autoLockMinutes);

  Future<void> setClipboardSeconds(int value) async {
    if (value <= 0) throw ArgumentError.value(value, 'value');
    await _prefs.setInt(_clipboardKey, value);
    notifyListeners();
  }

  Future<void> setLockWithWindows(bool value) async {
    await _prefs.setBool(_systemLockKey, value);
    notifyListeners();
  }

  Future<void> setAutoLockMinutes(int value) async {
    if (value <= 0) throw ArgumentError.value(value, 'value');
    await _prefs.setInt(_lockKey, value);
    notifyListeners();
  }
}
