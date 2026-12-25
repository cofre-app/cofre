import 'dart:ui' show AppExitResponse;
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pass/main.dart';
import 'package:pass/vault/entry_draft.dart';
import 'package:pass/vault/entry_view.dart';
import 'package:pass/vault/vault_repository.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'vault_repository_test.dart' show makeVault;
import 'vault_save_test.dart' show entryTitled;
import 'widget_test.dart' show unlockTap;

void main() {
  test('opening a vault with strong settings does not block the app', () async {
    final dir = await Directory.systemTemp.createTemp('pass_bg');
    final path = p.join(dir.path, 'v.kdbx');
    final repo = VaultRepository();
    (await repo.create(path, 'pw')).close();

    // The longest the app went without getting a turn while unlocking.
    var longest = Duration.zero;
    final total = Stopwatch()..start();
    var last = total.elapsed;
    final timer = Timer.periodic(const Duration(milliseconds: 5), (_) {
      final now = total.elapsed;
      if (now - last > longest) longest = now - last;
      last = now;
    });
    (await repo.open(path, 'pw')).close();
    timer.cancel();
    final end = total.elapsed;
    if (end - last > longest) longest = end - last;
    expect(longest, lessThan(end * 0.5), reason: 'blocked for $longest of $end');
    await dir.delete(recursive: true);
  });

  test('whenIdle waits for a running save', () async {
    final dir = await Directory.systemTemp.createTemp('pass_bg');
    final path = await makeVault(dir, 'pw');
    final repo = VaultRepository();
    final v = await repo.open(path, 'pw');
    final bank = entryTitled(v, 'Bank');
    (EntryDraft.fromEntry(bank)..notes = 'saved in time').applyTo(bank, v.file);
    final saving = repo.save(v);
    await repo.whenIdle();
    v.close(); // what locking does
    await saving;
    expect(EntryView(entryTitled(await repo.open(path, 'pw'), 'Bank')).notes, 'saved in time');
    await dir.delete(recursive: true);
  });

  testWidgets('closing the window clears a copied password', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var clipboard = '';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String;
      if (call.method == 'Clipboard.getData') return <String, dynamic>{'text': clipboard};
      return null;
    });
    final dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('pass_bg')))!;
    final path = (await tester.runAsync(() => makeVault(dir, 'pw')))!;
    SharedPreferences.setMockInitialValues({'lastVaultPath': path});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(PassApp(prefs: prefs, repository: VaultRepository()));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'pw');
    await unlockTap(tester);
    await tester.tap(find.text('Bank'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Copy').last);
    await tester.pump();
    expect(clipboard, isNotEmpty);

    final exit = tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(await exit, AppExitResponse.exit);
    expect(clipboard, isEmpty);
    expect(find.text('Unlock'), findsOneWidget);
    await tester.runAsync(() => dir.delete(recursive: true));
  });
}
