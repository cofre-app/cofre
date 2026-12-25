import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pass/app/app_settings.dart';
import 'package:pass/vault/entry_draft.dart';
import 'package:pass/vault/entry_view.dart';
import 'package:pass/vault/vault_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vault_repository_test.dart' show makeVault;
import 'vault_save_test.dart' show entryTitled;

const pw = 'right password';

void main() {
  late Directory dir;
  late String path;
  final repo = VaultRepository();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pass_settings');
    path = await makeVault(dir, pw);
  });
  tearDown(() => dir.delete(recursive: true));

  group('app settings', () {
    test('start with the defaults and remember changes', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final s = AppSettings(prefs);
      expect(s.clipboardClearAfter, const Duration(seconds: 12));
      expect(s.autoLockAfter, const Duration(minutes: 5));

      var told = 0;
      s.addListener(() => told++);
      await s.setClipboardSeconds(30);
      await s.setAutoLockMinutes(15);
      expect(told, 2);

      final again = AppSettings(prefs);
      expect(again.clipboardSeconds, 30);
      expect(again.autoLockMinutes, 15);
    });

    test('zero or negative times are refused', () async {
      SharedPreferences.setMockInitialValues({});
      final s = AppSettings(await SharedPreferences.getInstance());
      expect(() => s.setClipboardSeconds(0), throwsArgumentError);
      expect(() => s.setAutoLockMinutes(-1), throwsArgumentError);
    });
  });

  test('the history limit is saved in the vault and applied on the next change', () async {
    final v = await repo.open(path, pw);
    for (final p in ['a', 'b', 'c']) {
      final bank = entryTitled(v, 'Bank');
      (EntryDraft.fromEntry(bank)..password = p).applyTo(bank, v.file);
      await repo.save(v);
    }
    expect(entryTitled(v, 'Bank').history.length, 3); // second-pass, a, b

    await repo.setHistoryLimit(v, 2);
    expect(v.hasUnsavedChanges, isFalse);

    final again = await repo.open(path, pw);
    expect(again.historyLimit, 2);
    expect(entryTitled(again, 'Bank').history.length, 3); // nothing removed yet

    final bank = entryTitled(again, 'Bank');
    (EntryDraft.fromEntry(bank)..password = 'd').applyTo(bank, again.file);
    await repo.save(again);
    final history = entryTitled(await repo.open(path, pw), 'Bank').history;
    expect(history.map((h) => EntryView(h).password), ['b', 'c']); // the newest two
  });

  test('the master password can be changed', () async {
    final v = await repo.open(path, pw);
    expect(repo.isMasterPassword(v, pw), isTrue);
    expect(repo.isMasterPassword(v, 'something else'), isFalse);

    await repo.changeMasterPassword(v, 'new password');
    expect(v.hasUnsavedChanges, isFalse);
    expect(repo.isMasterPassword(v, 'new password'), isTrue);

    await expectLater(
      repo.open(path, pw),
      throwsA(isA<OpenVaultException>().having((e) => e.error, 'error', OpenVaultError.wrongPassword)),
    );
    final reopened = await repo.open(path, 'new password');
    expect(EntryView(entryTitled(reopened, 'Bank')).password, 'second-pass');
  });

  test('changing the password still combines in changes another device saved with the old one', () async {
    final laptop = await repo.open(path, pw);
    final phone = await VaultRepository().open(path, pw);
    final pBank = entryTitled(phone, 'Bank');
    (EntryDraft.fromEntry(pBank)..notes = 'from phone').applyTo(pBank, phone.file);
    await VaultRepository().save(phone);

    final result = await repo.changeMasterPassword(laptop, 'new password');
    expect(result.mergedChanges, greaterThan(0));

    final after = await repo.open(path, 'new password');
    expect(EntryView(entryTitled(after, 'Bank')).notes, 'from phone');
  });

  test('a password change that could not be saved is still pending, and saves later', () async {
    final v = await repo.open(path, pw);
    final moved = '$path.moved';
    await File(path).rename(moved);
    await expectLater(repo.changeMasterPassword(v, 'new password'), throwsA(isA<SaveVaultException>()));
    expect(v.hasUnsavedChanges, isTrue);

    await File(moved).rename(path);
    await repo.save(v);
    expect(v.hasUnsavedChanges, isFalse);
    await repo.open(path, 'new password');
  });
}
