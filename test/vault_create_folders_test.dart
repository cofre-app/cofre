import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kdbx/kdbx.dart';
import 'package:pass/vault/entry_draft.dart';
import 'package:pass/vault/entry_view.dart';
import 'package:pass/vault/folders.dart';
import 'package:pass/vault/vault_repository.dart';
import 'package:path/path.dart' as p;

import 'vault_repository_test.dart' show makeVault;

void main() {
  late Directory dir;
  final repo = VaultRepository();

  setUp(() async => dir = await Directory.systemTemp.createTemp('pass_create'));
  tearDown(() => dir.delete(recursive: true));

  group('new vault', () {
    test('is created with strong settings and opens with its password', () async {
      final path = p.join(dir.path, 'Family.kdbx');
      final v = await repo.create(path, 'new master');
      expect(v.hasUnsavedChanges, isFalse);
      expect(v.name, 'Family');

      // Add an entry and save, as the app would right after creating it.
      EntryDraft(title: 'First', password: 'x', folder: v.rootGroup).createIn(v.file);
      await repo.save(v);

      final again = await repo.open(path, 'new master');
      expect(again.rootGroup.getAllEntries().map((e) => EntryView(e).title), ['First']);
      expect(again.historyLimit, 10);
      final kdf = again.file.header.readKdfParameters;
      expect(KeyEncrypterKdf.kdfTypeFor(kdf), KdfType.Argon2);
      expect(KdfField.memory.read(kdf), 64 * 1024 * 1024);
      expect(KdfField.iterations.read(kdf), 2);
      expect(KdfField.parallelism.read(kdf), 2);
      await expectLater(repo.open(path, 'wrong'), throwsA(isA<OpenVaultException>()));
    });

    test('never overwrites an existing file', () async {
      final path = await makeVault(dir, 'old');
      final before = await File(path).readAsBytes();
      await expectLater(
        repo.create(path, 'new master'),
        throwsA(isA<CreateVaultException>().having((e) => e.error, 'error', CreateVaultError.alreadyExists)),
      );
      expect(await File(path).readAsBytes(), before);
    });

    test('an empty master password is refused', () async {
      await expectLater(repo.create(p.join(dir.path, 'x.kdbx'), ''), throwsArgumentError);
      expect(File(p.join(dir.path, 'x.kdbx')).existsSync(), isFalse);
    });
  });

  group('folders', () {
    test('can be added inside others and renamed, and are saved', () async {
      final path = await makeVault(dir, 'pw');
      final v = await repo.open(path, 'pw');
      final banking = v.rootGroup.groups.single;

      final cards = createFolder(v.file, banking, '  Cards ');
      createFolder(v.file, v.rootGroup, 'Email');
      await repo.save(v);
      expect(renameFolder(cards, 'Credit cards'), isTrue);
      expect(renameFolder(cards, 'Credit cards'), isFalse); // no change
      await repo.save(v);

      final again = await repo.open(path, 'pw');
      final names = again.rootGroup.groups.map((g) => g.name.get()).toSet();
      expect(names, containsAll(['Banking', 'Email']));
      final b = again.rootGroup.groups.firstWhere((g) => g.name.get() == 'Banking');
      expect(b.groups.map((g) => g.name.get()), ['Credit cards']);
      expect(EntryView(b.entries.single).title, 'Bank'); // entries stay where they were
    });

    test('names are checked', () async {
      final v = await repo.open(await makeVault(dir, 'pw'), 'pw');
      final root = v.rootGroup;
      final banking = root.groups.single;
      expect(checkFolderName('   ', root), isNotNull);
      expect(checkFolderName('banking', root), isNotNull); // same name, any case
      expect(checkFolderName('Banking', banking), isNull); // fine inside another folder
      expect(checkFolderName('Banking', root, renaming: banking), isNull); // its own name
      expect(() => createFolder(v.file, root, 'BANKING'), throwsArgumentError);
      createFolder(v.file, root, 'Email');
      expect(() => renameFolder(banking, 'email'), throwsArgumentError);
    });
  });
}
