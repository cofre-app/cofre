// Makes the throwaway vault for run.py:
//   flutter test tools/e2e/make_vault.dart --dart-define=OUT=C:/some/folder/e2e.kdbx
import 'package:flutter_test/flutter_test.dart';
import 'package:pass/vault/entry_draft.dart';
import 'package:pass/vault/vault_repository.dart';

void main() {
  test('make the vault', () async {
    final repo = VaultRepository();
    final v = await repo.create(const String.fromEnvironment('OUT'), 'e2e');
    void add(String title, String user, String password, String url) =>
        EntryDraft(title: title, userName: user, password: password, url: url, folder: v.rootGroup).createIn(v.file);
    add('Shop', 'ana', 'shop-ñ"<pw>', 'https://shop.example/login');
    add('Two step', 'ana@mail.example', 'step-pw', 'www.step.example');
    add('Mail work', 'work', 'work-pw', 'mail.example');
    add('Mail <b>home</b>', 'home', 'home-pw', 'mail.example');
    add('Plain', 'plain', 'plain-pw', 'http://plain.example');
    await repo.save(v);
  });
}
