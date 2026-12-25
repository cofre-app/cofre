import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kdbx/kdbx.dart';
import 'package:pass/vault/entry_view.dart';
import 'package:pass/vault/vault_repository.dart';

/// Builds a small vault the way KeePass would lay it out, saved to [dir].
Future<String> makeVault(Directory dir, String password) async {
  final creds = Credentials(ProtectedValue.fromString(password));
  final file = KdbxFormat().create(creds, 'Test vault');
  final banking = file.createGroup(parent: file.body.rootGroup, name: 'Banking');
  final entry = KdbxEntry.create(file, banking);
  banking.addEntry(entry);
  entry.setString(KdbxKeyCommon.TITLE, PlainValue('Bank'));
  entry.setString(KdbxKeyCommon.USER_NAME, PlainValue('me@example.com'));
  entry.setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString('first-pass'));
  entry.setString(KdbxKey('PIN'), ProtectedValue.fromString('1234'));
  // A second save of the password creates one history version.
  entry.setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString('second-pass'));
  final path = '${dir.path}${Platform.pathSeparator}test.kdbx';
  await File(path).writeAsBytes(await file.save());
  return path;
}

void main() {
  late Directory dir;
  late String path;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pass_test');
    path = await makeVault(dir, 'right password');
  });
  tearDownAll(() => dir.delete(recursive: true));

  final repo = VaultRepository();

  test('opens with the right password and reads entries', () async {
    final vault = await repo.open(path, 'right password');
    final entries = vault.rootGroup.getAllEntries().map(EntryView.new).toList();
    expect(entries, hasLength(1));
    final bank = entries.single;
    expect(bank.title, 'Bank');
    expect(bank.userName, 'me@example.com');
    expect(bank.password, 'second-pass');
    expect(bank.folderName, 'Banking');
    expect(bank.customFields.single.name, 'PIN');
    expect(bank.customFields.single.hidden, isTrue);
    vault.close();
  });

  test('rejects a wrong password', () async {
    expect(
      () => repo.open(path, 'wrong password'),
      throwsA(isA<OpenVaultException>().having((e) => e.error, 'error', OpenVaultError.wrongPassword)),
    );
  });

  test('reports a missing file', () async {
    expect(
      () => repo.open('${dir.path}${Platform.pathSeparator}nope.kdbx', 'x'),
      throwsA(isA<OpenVaultException>().having((e) => e.error, 'error', OpenVaultError.notFound)),
    );
  });

  test('reports a file that is not a vault', () async {
    final junk = File('${dir.path}${Platform.pathSeparator}junk.kdbx');
    await junk.writeAsString('this is not a vault');
    expect(
      () => repo.open(junk.path, 'x'),
      throwsA(isA<OpenVaultException>().having((e) => e.error, 'error', OpenVaultError.notAVault)),
    );
  });

  test('never changes the vault file when opening it', () async {
    final before = await File(path).readAsBytes();
    final vault = await repo.open(path, 'right password');
    vault.close();
    expect(await File(path).readAsBytes(), before);
  });

}
