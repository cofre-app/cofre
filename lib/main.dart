import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app_settings.dart';
import 'app/browser_link.dart';
import 'app/carry_over.dart';
import 'app/secure_clipboard.dart';
import 'app/theme.dart';
import 'l10n/strings.dart';
import 'ui/create_vault_screen.dart';
import 'ui/start_screen.dart';
import 'ui/unlock_screen.dart';
import 'ui/vault_screen.dart';
import 'vault/vault_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Settings and backups live in the app's own folder on this computer, outside
  // the synced cloud folder.
  final support = await getApplicationSupportDirectory();
  // Before the app was named Cofre, that folder was dev.pass\pass.
  await carryOverData(Directory(p.join(support.parent.parent.path, 'dev.pass', 'pass')), support);
  final prefs = await SharedPreferences.getInstance();
  final repository = VaultRepository(backupRoot: Directory(p.join(support.path, 'backups')));
  runApp(PassApp(prefs: prefs, repository: repository));
}

class PassApp extends StatefulWidget {
  const PassApp({super.key, required this.prefs, this.repository});

  final SharedPreferences prefs;
  final VaultRepository? repository;

  @override
  State<PassApp> createState() => _PassAppState();
}

class _PassAppState extends State<PassApp> {
  late final _settings = AppSettings(widget.prefs);
  late final _repository = widget.repository ?? VaultRepository();

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds when the language setting changes.
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => MaterialApp(
        onGenerateTitle: (context) => Strings.of(context).appName,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: _settings.locale,
        supportedLocales: Strings.supported,
        localizationsDelegates: const [StringsDelegate(), ...GlobalMaterialLocalizations.delegates],
        // Spanish for any Spanish-speaking region; English for everything else.
        localeResolutionCallback: (locale, _) =>
            locale?.languageCode == 'es' ? const Locale('es') : const Locale('en'),
        home: AppShell(prefs: widget.prefs, settings: _settings, repository: _repository),
      ),
    );
  }
}

/// Decides which screen shows: start, unlock or the open vault.
/// Also locks the vault after the time chosen in settings without mouse or
/// keyboard use ([autoLockAfter] overrides that, for tests).
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.prefs,
    required this.settings,
    required this.repository,
    this.autoLockAfter,
  });

  final SharedPreferences prefs;
  final AppSettings settings;
  final VaultRepository repository;
  final Duration? autoLockAfter;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _lastVaultKey = 'lastVaultPath';

  AppSettings get _settings => widget.settings;
  late final _clipboard = SecureClipboard(clearAfter: _settings.clipboardClearAfter);
  String? _vaultPath;
  OpenedVault? _vault;
  bool _creating = false;
  Timer? _idle;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _vaultPath = widget.prefs.getString(_lastVaultKey);
    HardwareKeyboard.instance.addHandler(_onKey);
    _settings.addListener(_settingsChanged);
    _system.setMethodCallHandler(_onSystemEvent);
    _lifecycle = AppLifecycleListener(onExitRequested: _onExit);
  }

  /// Closing the window: don't leave a copied password on the clipboard, and
  /// let a running save finish.
  Future<AppExitResponse> _onExit() async {
    try {
      await _clipboard.clearNow();
      await _lock().timeout(const Duration(seconds: 15));
    } catch (_) {
      // Never keep the app from closing.
    }
    return AppExitResponse.exit;
  }

  /// Messages from the Windows side (windows/runner/flutter_window.cpp).
  static const _system = MethodChannel('pass/system');

  final _vaultScreen = VaultScreenController();

  late final _browserLink = BrowserLink(
    settings: _settings,
    vault: () => _vault,
    askToAllow: _askToAllowBrowser,
    offerToSave: (login) => _vault != null && _vaultScreen.offer(login),
    show: () => _system.invokeMethod<void>('bringToFront').ignore(),
    used: _resetIdle,
  );

  Future<bool?> _askToAllowBrowser(String browser) => showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) {
        final t = Strings.of(c);
        return AlertDialog(
          title: Text(t.allowBrowserTitle(browser)),
          content: SizedBox(width: 420, child: Text(t.allowBrowserBody(browser))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t.dontAllow)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t.allow)),
          ],
        );
      },
    );

  Future<Object?> _onSystemEvent(MethodCall call) async {
    if (call.method == 'browserRequest') return _browserLink.handle(call.arguments as String);
    if (!_settings.lockWithWindows) return null;
    if (call.method == 'sessionLocked' || call.method == 'suspending') {
      await _lock();
    }
    return null;
  }

  void _settingsChanged() {
    _clipboard.clearAfter = _settings.clipboardClearAfter;
    _resetIdle(); // start counting again with the new time
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _system.setMethodCallHandler(null);
    _lifecycle.dispose();
    _settings.removeListener(_settingsChanged);
    _idle?.cancel();
    _clipboard.clearNow();
    _clipboard.dispose();
    _vault?.close();
    super.dispose();
  }

  bool _onKey(KeyEvent _) {
    _resetIdle();
    return false; // never swallow keys
  }

  void _resetIdle() {
    if (_vault == null) return;
    _idle?.cancel();
    _idle = Timer(widget.autoLockAfter ?? _settings.autoLockAfter, _lock);
  }

  void _chooseVault(String path) {
    widget.prefs.setString(_lastVaultKey, path);
    setState(() => _vaultPath = path);
  }

  void _created(OpenedVault vault) {
    widget.prefs.setString(_lastVaultKey, vault.path);
    setState(() {
      _creating = false;
      _vaultPath = vault.path;
      _vault = vault;
    });
    _resetIdle();
  }

  void _unlocked(OpenedVault vault) {
    setState(() => _vault = vault);
    _resetIdle();
  }

  Future<void> _lock() async {
    _idle?.cancel();
    _idle = null;
    _clipboard.clearNow();
    final v = _vault;
    if (v == null) return;
    // Let a running save finish, and the screen that started it react, before
    // the vault is closed.
    await widget.repository.whenIdle();
    await Future<void>.delayed(Duration.zero);
    if (!mounted || !identical(_vault, v)) return;
    // One more try for changes whose save failed earlier. If it fails again,
    // the repository has already kept an encrypted copy of them in backups.
    if (v.hasUnsavedChanges) {
      try {
        await widget.repository.save(v);
      } catch (_) {}
    }
    if (!mounted || !identical(_vault, v)) return;
    // Close the editor and any dialogs so nothing from the vault stays visible.
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _vault = null);
    v.close();
  }

  @override
  Widget build(BuildContext context) {
    final vault = _vault;
    final Widget screen;
    if (vault != null) {
      screen = VaultScreen(vault: vault, repository: widget.repository, clipboard: _clipboard,
        settings: _settings,
        controller: _vaultScreen,
        onLock: _lock,
      );
    } else if (_creating) {
      screen = CreateVaultScreen(
        repository: widget.repository,
        onCreated: _created,
        onBack: () => setState(() => _creating = false),
      );
    } else if (_vaultPath != null) {
      screen = UnlockScreen(
        key: ValueKey(_vaultPath),
        vaultPath: _vaultPath!,
        repository: widget.repository,
        onUnlocked: _unlocked,
        onChooseOther: () => setState(() => _vaultPath = null),
      );
    } else {
      screen = StartScreen(
        onVaultChosen: _chooseVault,
        onCreateNew: () => setState(() => _creating = true),
      );
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetIdle(),
      onPointerHover: (_) => _resetIdle(),
      onPointerSignal: (_) => _resetIdle(),
      child: screen,
    );
  }
}
