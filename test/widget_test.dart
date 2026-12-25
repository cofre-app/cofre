import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pass/main.dart';
import 'package:pass/vault/entry_view.dart';
import 'package:pass/vault/vault_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vault_repository_test.dart' show makeVault;

/// Taps Unlock and lets the real file reading and key derivation finish.
Future<void> unlockTap(WidgetTester tester) async {
  await tester.pump(); // the button enables once a password is typed
  await tester.tap(find.text('Unlock'));
  await tester.pump(const Duration(milliseconds: 20));
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('with no vault chosen, the start screen shows', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(PassApp(prefs: prefs));
    await tester.pump(); // translations load
    expect(find.text('Open your vault'), findsOneWidget);
    expect(find.text('Open vault file…'), findsOneWidget);
  });

  testWidgets('the language setting switches the app to Spanish', (tester) async {
    SharedPreferences.setMockInitialValues({'language': 'es'});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(PassApp(prefs: prefs));
    await tester.pumpAndSettle();
    expect(find.text('Abre tu bóveda'), findsOneWidget);
    expect(find.text('Crear una bóveda nueva…'), findsOneWidget);
  });

  testWidgets('unlock, see entries, then lock', (tester) async {
    final dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('pass_ui')))!;
    final path = (await tester.runAsync(() => makeVault(dir, 'pw')))!;
    SharedPreferences.setMockInitialValues({'lastVaultPath': path});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(PassApp(prefs: prefs, repository: VaultRepository()));
    await tester.pump(); // translations load

    expect(find.text('test'), findsOneWidget); // vault name on the unlock screen

    // Wrong password first.
    await tester.enterText(find.byType(TextField), 'nope');
    await unlockTap(tester);
    expect(find.textContaining("didn't work"), findsOneWidget);

    // Then the right one.
    await tester.enterText(find.byType(TextField), 'pw');
    await unlockTap(tester);
    expect(find.text('Bank'), findsOneWidget);
    expect(find.text('Banking'), findsOneWidget);

    // Settings opens and shows this computer's times and the vault's limit.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('12 seconds'), findsOneWidget);
    expect(find.text('5 minutes'), findsOneWidget);
    expect(find.text('Change master password…'), findsOneWidget);
    await tester.tap(find.text('Back to entries'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lock'));
    await tester.pumpAndSettle();
    expect(find.text('Unlock'), findsOneWidget);

    await tester.runAsync(() => dir.delete(recursive: true));
  });

  testWidgets('logins from the browser are checked in the editor, then saved', (tester) async {
    tester.view.physicalSize = const Size(1200, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('pass_ui')))!;
    final path = (await tester.runAsync(() => makeVault(dir, 'pw')))!;
    SharedPreferences.setMockInitialValues({'lastVaultPath': path});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(PassApp(prefs: prefs, repository: VaultRepository()));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'pw');
    await unlockTap(tester);

    // What windows/runner/flutter_window.cpp sends for a browser request.
    Future<Map> ask(String type, [Map<String, Object?> more = const {}]) async {
      final reply = Completer<Map>();
      final request = jsonEncode({'type': type, 'token': 'a' * 64, 'browser': 'Edge', 'url': 'https://new.example', ...more});
      unawaited(tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'pass/system',
        const StandardMethodCodec().encodeMethodCall(MethodCall('browserRequest', request)),
        (d) => reply.complete(jsonDecode(const StandardMethodCodec().decodeEnvelope(d!) as String) as Map),
      ));
      await tester.pumpAndSettle();
      return reply.future;
    }

    Future<void> finishSaving() async {
      await tester.tap(find.text('Save'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      }
      await tester.pumpAndSettle();
    }

    expect(await ask('find'), {'status': 'approvalNeeded'});
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(await ask('save', {'user': 'ana', 'password': 'one'}), {'status': 'ok'});
    expect(find.textContaining('Login for new.example from Edge'), findsOneWidget);
    expect(await ask('save', {'user': 'eve', 'password': 'x'}), {'status': 'busy'});
    expect(find.text('ana'), findsOneWidget);

    // Leaving asks first, and saves nothing.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect((await ask('find'))['entries'], isEmpty);

    await ask('save', {'user': 'ana', 'password': 'one'});
    await finishSaving();
    final entry = ((await ask('find'))['entries'] as List).single as Map;
    expect((entry['title'], entry['user']), ('new.example', 'ana'));

    // Changing the password: saved without touching anything else first.
    await ask('save', {'user': 'ana', 'password': 'two', 'entry': entry['id']});
    expect(find.textContaining('New password for new.example'), findsOneWidget);
    await finishSaving();
    expect(find.textContaining('New password for'), findsNothing);

    // From the file itself: the new password, with the old one in its history.
    final onDisk = (await tester.runAsync(() => VaultRepository().open(path, 'pw')))!;
    final saved = onDisk.rootGroup.getAllEntries().singleWhere((e) => e.label == 'new.example');
    expect(EntryView(saved).password, 'two');
    expect(EntryView(saved).url, 'https://new.example');
    expect(EntryView(saved.history.last).password, 'one');

    await tester.tap(find.text('Lock'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => dir.delete(recursive: true));
  });

  for (final enabled in [true, false]) {
    testWidgets('when Windows locks, the vault ${enabled ? 'locks' : 'stays open if that is turned off'}',
        (tester) async {
      final dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('pass_ui')))!;
      final path = (await tester.runAsync(() => makeVault(dir, 'pw')))!;
      SharedPreferences.setMockInitialValues({'lastVaultPath': path, 'lockWithWindows': enabled});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(PassApp(prefs: prefs, repository: VaultRepository()));
    await tester.pump(); // translations load
      await tester.enterText(find.byType(TextField), 'pw');
      await unlockTap(tester);
      expect(find.text('Bank'), findsOneWidget);

      // What windows/runner/flutter_window.cpp sends on Win+L.
      final message = const StandardMethodCodec().encodeMethodCall(const MethodCall('sessionLocked'));
      // Not awaited: locking needs the test clock, which only moves when pumped.
      unawaited(tester.binding.defaultBinaryMessenger.handlePlatformMessage('pass/system', message, (_) {}));
      await tester.pumpAndSettle();
      expect(find.text('Unlock'), enabled ? findsOneWidget : findsNothing);
      expect(find.text('Bank'), enabled ? findsNothing : findsOneWidget);

      await tester.runAsync(() => dir.delete(recursive: true));
    });
  }
}
