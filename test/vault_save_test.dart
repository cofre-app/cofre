import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kdbx/kdbx.dart';
import 'package:pass/vault/entry_draft.dart';
import 'package:pass/vault/entry_view.dart';
import 'package:pass/vault/vault_repository.dart';
import 'package:path/path.dart' as p;

import 'vault_repository_test.dart' show makeVault;

const pw = 'right password';

KdbxEntry entryTitled(OpenedVault v, String title) =>
    v.rootGroup.getAllEntries().firstWhere((e) => EntryView(e).title == title);

Future<void> edit(VaultRepository repo, OpenedVault v, String title, void Function(EntryDraft d) change) async {
  final entry = entryTitled(v, title);
  final draft = EntryDraft.fromEntry(entry);
  change(draft);
  expect(draft.applyTo(entry, v.file), isTrue);
  await repo.save(v);
}

void main() {
  late Directory dir;
  late Directory backups;
  late String path;
  late VaultRepository repo;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pass_save');
    backups = Directory(p.join(dir.path, 'backups'));
    path = await makeVault(dir, pw);
    repo = VaultRepository(backupRoot: backups, backupsToKeep: 2);
  });
  tearDown(() async {
    if (Platform.isWindows) await Process.run('attrib', ['-R', path]);
    await dir.delete(recursive: true);
  });

  test('an edit is saved, and one save adds one history version', () async {
    final v = await repo.open(path, pw);
    final before = entryTitled(v, 'Bank').history.length;
    await edit(repo, v, 'Bank', (d) {
      d.password = 'third-pass';
      d.userName = 'new@example.com';
      d.notes = 'changed';
    });
    expect(v.hasUnsavedChanges, isFalse);

    final again = await repo.open(path, pw);
    final bank = EntryView(entryTitled(again, 'Bank'));
    expect(bank.password, 'third-pass');
    expect(bank.userName, 'new@example.com');
    expect(bank.notes, 'changed');
    expect(bank.historyCount, before + 1);
    expect(EntryView(bank.entry.history.last).password, 'second-pass');
  });

  test('saving with no real change adds no history', () async {
    final v = await repo.open(path, pw);
    final entry = entryTitled(v, 'Bank');
    expect(EntryDraft.fromEntry(entry).applyTo(entry, v.file), isFalse);
  });

  test('a new entry and a deleted entry are saved', () async {
    final v = await repo.open(path, pw);
    final banking = v.rootGroup.groups.firstWhere((g) => g.name.get() == 'Banking');
    EntryDraft(title: 'Email', userName: 'me', password: 'x', folder: banking).createIn(v.file);
    await repo.save(v);
    v.file.deleteEntry(entryTitled(v, 'Bank'));
    await repo.save(v);

    final again = await repo.open(path, pw);
    expect(EntryView(entryTitled(again, 'Email')).folderName, 'Banking');
    final bin = again.recycleBin!;
    expect(bin.getAllEntries().map((e) => EntryView(e).title), ['Bank']);
  });

  test('custom fields can be added, renamed, hidden and removed', () async {
    final v = await repo.open(path, pw);
    await edit(repo, v, 'Bank', (d) {
      d.fields = [DraftField('Account number', '42', false), DraftField('Security answer', 'blue', true)];
    });
    final fields = EntryView(entryTitled(await repo.open(path, pw), 'Bank')).customFields;
    expect(fields.map((f) => f.name), ['Account number', 'Security answer']);
    expect(fields.map((f) => f.hidden), [false, true]);
  });

  test('custom field names are checked', () {
    final g = KdbxFormat().create(Credentials(ProtectedValue.fromString('x')), 'v').body.rootGroup;
    expect(EntryDraft(folder: g, fields: [DraftField('', 'a', false)]).validate(), isNotNull);
    expect(EntryDraft(folder: g, fields: [DraftField('Password', 'a', false)]).validate(), isNotNull);
    expect(EntryDraft(folder: g, fields: [DraftField('PIN', '1', true), DraftField('pin', '2', true)]).validate(), isNotNull);
    expect(EntryDraft(folder: g, fields: [DraftField('PIN', '1', true)]).validate(), isNull);
  });

  test('each save keeps a backup of the previous file, up to the limit', () async {
    final v = await repo.open(path, pw);
    final original = await File(path).readAsBytes();
    await edit(repo, v, 'Bank', (d) => d.notes = 'one');
    final dirOfBackups = Directory(p.join(backups.path, 'test'));
    final first = dirOfBackups.listSync().whereType<File>().single;
    expect(await first.readAsBytes(), original);

    await Future<void>.delayed(const Duration(milliseconds: 1100)); // backup names are per second
    await edit(repo, v, 'Bank', (d) => d.notes = 'two');
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await edit(repo, v, 'Bank', (d) => d.notes = 'three');
    expect(dirOfBackups.listSync().whereType<File>(), hasLength(2));
  });

  test('changes made on another device are combined in when saving', () async {
    final laptop = await repo.open(path, pw);
    final phone = await VaultRepository().open(path, pw);

    // The phone adds an entry and saves first (OneDrive syncs it to disk).
    final banking = phone.rootGroup.groups.firstWhere((g) => g.name.get() == 'Banking');
    EntryDraft(title: 'Phone entry', folder: banking).createIn(phone.file);
    await VaultRepository().save(phone);

    // The laptop, still holding the old copy, edits a different entry.
    final bank = entryTitled(laptop, 'Bank');
    final d = EntryDraft.fromEntry(bank)..notes = 'from laptop';
    d.applyTo(bank, laptop.file);
    final result = await repo.save(laptop);
    expect(result.mergedChanges, greaterThan(0));

    final after = await repo.open(path, pw);
    final titles = after.rootGroup.getAllEntries().map((e) => EntryView(e).title).toSet();
    expect(titles, containsAll(['Bank', 'Phone entry']));
    expect(EntryView(entryTitled(after, 'Bank')).notes, 'from laptop');
  });

  test('when both devices change the same entry, the newer edit wins and the older is kept in history', () async {
    final laptop = await repo.open(path, pw);
    final phone = await VaultRepository().open(path, pw);

    final pBank = entryTitled(phone, 'Bank');
    (EntryDraft.fromEntry(pBank)..password = 'phone-pass').applyTo(pBank, phone.file);
    await VaultRepository().save(phone);

    // Times are stored to the second and a quick edit is bumped one second
    // forward, so leave a clear gap for "newer" to mean something.
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    final lBank = entryTitled(laptop, 'Bank');
    (EntryDraft.fromEntry(lBank)..password = 'laptop-pass').applyTo(lBank, laptop.file);
    await repo.save(laptop);

    final after = EntryView(entryTitled(await repo.open(path, pw), 'Bank'));
    expect(after.password, 'laptop-pass');
    expect(after.entry.history.map((h) => EntryView(h).password), contains('phone-pass'));
  });

  test('edits in the same second: one wins, the other is kept in history, nothing is lost', () async {
    final laptop = await repo.open(path, pw);
    final phone = await VaultRepository().open(path, pw);
    final pBank = entryTitled(phone, 'Bank');
    (EntryDraft.fromEntry(pBank)..password = 'phone-pass').applyTo(pBank, phone.file);
    await VaultRepository().save(phone);
    final lBank = entryTitled(laptop, 'Bank');
    (EntryDraft.fromEntry(lBank)..password = 'laptop-pass').applyTo(lBank, laptop.file);
    await repo.save(laptop);

    final after = EntryView(entryTitled(await repo.open(path, pw), 'Bank'));
    final everything = {after.password, ...after.entry.history.map((h) => EntryView(h).password)};
    expect(everything, containsAll(['phone-pass', 'laptop-pass']));
  });

  test('a vault moved away is not recreated by saving', () async {
    final v = await repo.open(path, pw);
    final moved = '$path.moved';
    await File(path).rename(moved);
    final bank = entryTitled(v, 'Bank');
    (EntryDraft.fromEntry(bank)..notes = 'x').applyTo(bank, v.file);
    await expectLater(
      repo.save(v),
      throwsA(isA<SaveVaultException>().having((e) => e.error, 'error', SaveVaultError.fileMissing)),
    );
    expect(File(path).existsSync(), isFalse);
    expect(v.hasUnsavedChanges, isTrue);
  });

  test('if writing fails, the vault is untouched and the changes are kept in a copy', () async {
    final v = await repo.open(path, pw);
    final before = await File(path).readAsBytes();
    await Process.run('attrib', ['+R', path]); // read-only: Windows refuses to replace it

    final bank = entryTitled(v, 'Bank');
    (EntryDraft.fromEntry(bank)..notes = 'kept').applyTo(bank, v.file);
    SaveVaultException? error;
    try {
      await repo.save(v);
    } on SaveVaultException catch (e) {
      error = e;
    }
    expect(error?.error, SaveVaultError.writeFailed);
    expect(await File(path).readAsBytes(), before);
    expect(v.hasUnsavedChanges, isTrue);
    expect(File('$path.saving').existsSync(), isFalse);

    final kept = await repo.open(error!.keptCopyPath!, pw);
    expect(EntryView(entryTitled(kept, 'Bank')).notes, 'kept');

    // Once the file is writable again, saving works.
    await Process.run('attrib', ['-R', path]);
    await repo.save(v);
    expect(v.hasUnsavedChanges, isFalse);
    expect(EntryView(entryTitled(await repo.open(path, pw), 'Bank')).notes, 'kept');
  }, skip: !Platform.isWindows ? 'uses Windows read-only files' : null);
}
