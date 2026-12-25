import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kdbx/kdbx.dart';
import 'package:pass/vault/entry_draft.dart';
import 'package:pass/vault/entry_view.dart';
import 'package:pass/vault/vault_repository.dart';
import 'package:path/path.dart' as p;

import 'vault_repository_test.dart' show makeVault;
import 'vault_save_test.dart' show entryTitled;

void main() {
  late Directory dir;
  late Directory backups;
  late String path;
  late VaultRepository repo;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pass_conflicts');
    backups = Directory(p.join(dir.path, 'backups'));
    path = await makeVault(dir, 'pw'); // test.kdbx
    repo = VaultRepository(backupRoot: backups);
  });
  tearDown(() => dir.delete(recursive: true));

  /// What a sync service does: another device's save lands as a separate file.
  Future<String> conflictCopy(String name, void Function(OpenedVault other) change) async {
    final other = await VaultRepository().open(path, 'pw');
    change(other);
    final copy = p.join(dir.path, name);
    await File(copy).writeAsBytes(await other.file.save());
    return copy;
  }

  test('copies named the way different sync services name them are found', () async {
    final names = [
      'test-DESKTOP-4F2K.kdbx', // OneDrive
      'test (1).kdbx', // Google Drive
      "test (Ana's conflicted copy 2026-12-18).kdbx", // Dropbox
      'test 2.kdbx', // iCloud
      'test.sync-conflict-20261218-101500-ABCDEFG.kdbx', // Syncthing
      'test (conflicted copy 2026-12-18 101500).kdbx', // Nextcloud
    ];
    for (final n in names) {
      await conflictCopy(n, (_) {});
    }
    final v = await repo.open(path, 'pw');
    final found = (await repo.findConflictCopies(v)).map(p.basename).toSet();
    expect(found, names.toSet());
  });

  test('other vaults in the same folder are not taken for copies', () async {
    // Someone else's vault with its own password.
    await File(p.join(dir.path, 'test-ana.kdbx'))
        .writeAsBytes(await File(await makeVault(await dir.createTemp(), 'ana')).readAsBytes());
    // A different vault that happens to use the same password.
    final f = KdbxFormat().create(Credentials(ProtectedValue.fromString('pw')), 'other');
    await File(p.join(dir.path, 'test-work.kdbx')).writeAsBytes(await f.save());
    // A file that isn't a vault at all, and one with a different name.
    await File(p.join(dir.path, 'test-notes.kdbx')).writeAsString('not a vault');
    await conflictCopy('family.kdbx', (_) {});

    final v = await repo.open(path, 'pw');
    expect(await repo.findConflictCopies(v), isEmpty);
    expect(await repo.findConflictCopies(v), isEmpty); // and again, from the remembered list
  });

  test('combining brings in the other device\'s changes and moves the copy to backups', () async {
    final copy = await conflictCopy('test (1).kdbx', (other) {
      final bank = entryTitled(other, 'Bank');
      (EntryDraft.fromEntry(bank)..notes = 'from the phone').applyTo(bank, other.file);
      final banking = other.rootGroup.groups.single;
      EntryDraft(title: 'Phone only', folder: banking).createIn(other.file);
    });

    final v = await repo.open(path, 'pw');
    // This device added something else meanwhile.
    EntryDraft(title: 'Laptop only', folder: v.rootGroup.groups.single).createIn(v.file);
    await repo.save(v);

    final result = await repo.combineConflictCopies(v, await repo.findConflictCopies(v));
    expect(result.mergedChanges, greaterThan(0));
    expect(File(copy).existsSync(), isFalse);
    final kept = Directory(p.join(backups.path, 'test', 'conflict copies')).listSync();
    expect(kept.map((f) => p.basename(f.path)).single, startsWith('test (1) '));

    final after = await repo.open(path, 'pw');
    final titles = after.rootGroup.getAllEntries().map((e) => EntryView(e).title).toSet();
    expect(titles, containsAll(['Bank', 'Phone only', 'Laptop only']));
    expect(EntryView(entryTitled(after, 'Bank')).notes, 'from the phone');
    expect(await repo.findConflictCopies(after), isEmpty);
  });

  test('if saving fails, the copy stays where it is', () async {
    final copy = await conflictCopy('test (1).kdbx', (_) {});
    final v = await repo.open(path, 'pw');
    await File(path).rename('$path.moved'); // the vault itself is gone
    await expectLater(repo.combineConflictCopies(v, [copy]), throwsA(isA<SaveVaultException>()));
    expect(File(copy).existsSync(), isTrue);
  });
}
