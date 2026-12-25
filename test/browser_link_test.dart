import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kdbx/kdbx.dart';
import 'package:pass/app/app_settings.dart';
import 'package:pass/app/browser_link.dart';
import 'package:pass/vault/entry_draft.dart';
import 'package:pass/vault/vault_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vault_repository_test.dart' show makeVault;

void main() {
  late Directory dir;
  late AppSettings settings;
  late BrowserLink link;
  OpenedVault? vault;
  var asked = 0, shown = 0, used = 0;
  late Completer<bool?> answer;
  final offered = <BrowserLogin>[];
  var free = true;
  final token = 'a' * 64;

  Future<Map<String, dynamic>> send(Map<String, Object?> m) async =>
      jsonDecode(await link.handle(jsonEncode(m))) as Map<String, dynamic>;
  Map<String, Object?> req(String type, {String url = 'https://shop.example', String? entry, String? by}) =>
      {'type': type, 'token': by ?? token, 'browser': 'Chrome', 'url': url, 'entry': ?entry};

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pass_link');
    SharedPreferences.setMockInitialValues({});
    settings = AppSettings(await SharedPreferences.getInstance());
    vault = await VaultRepository().open(await makeVault(dir, 'pw'), 'pw');
    final folder = vault!.rootGroup.groups.single;
    EntryDraft(title: 'Shop', userName: 'me', password: 'shop-pw', url: 'https://shop.example', folder: folder)
        .createIn(vault!.file);
    asked = shown = used = 0;
    offered.clear();
    free = true;
    answer = Completer();
    link = BrowserLink(
      settings: settings,
      vault: () => vault,
      askToAllow: (_) {
        asked++;
        return answer.future;
      },
      offerToSave: (login) {
        if (free) offered.add(login);
        return free;
      },
      show: () => shown++,
      used: () => used++,
    );
  });
  tearDown(() => dir.delete(recursive: true));

  Future<void> allow() async {
    await send(req('find'));
    answer.complete(true);
    await pumpEventQueue();
  }

  test('nothing is told to a browser that is not allowed', () async {
    expect(await send(req('find')), {'status': 'approvalNeeded'});
    expect(await send(req('login', entry: 'x')), {'status': 'approvalNeeded'});
    expect(asked, 1, reason: 'one question, however many requests');
    answer.complete(false);
    await pumpEventQueue();
    expect(await send(req('find')), {'status': 'declined'});
    expect(asked, 1);
    expect(settings.browsers, isEmpty);
  });

  test('locking while the question is open is not a no', () async {
    await send(req('find'));
    answer.complete(null);
    await pumpEventQueue();
    answer = Completer();
    expect(await send(req('find')), {'status': 'approvalNeeded'});
    expect(asked, 2);
  });

  test('an allowed browser gets matching entries, then one login', () async {
    await allow();
    final found = await send(req('find'));
    expect(found['status'], 'ok');
    final entry = (found['entries'] as List).single as Map;
    expect(entry['title'], 'Shop');
    expect(jsonEncode(found), isNot(contains('shop-pw')));
    expect(used, 0);
    expect(await send(req('login', entry: entry['id'] as String)), {'status': 'ok', 'user': 'me', 'password': 'shop-pw'});
    expect(used, 1);
    // The same entry is refused for another site.
    expect(await send(req('login', entry: entry['id'] as String, url: 'https://evil.example')), {'status': 'error'});
  });

  test('another browser needs its own permission, and permission can be removed', () async {
    await allow();
    answer = Completer();
    expect(await send(req('find', by: 'b' * 64)), {'status': 'approvalNeeded'});
    expect(settings.browsers.single.id, isNot(contains(token)));
    await settings.removeBrowser(settings.browsers.single.id);
    expect((await send(req('find')))['status'], 'approvalNeeded');
  });

  test('a locked vault answers nothing and asks nothing', () async {
    await allow();
    vault = null;
    expect(await send(req('find')), {'status': 'locked'});
    expect(await send(req('find', by: 'c' * 64)), {'status': 'locked'});
    expect(asked, 1);
  });

  test('entries in the recycle bin are left out', () async {
    await allow();
    final e = vault!.rootGroup.getAllEntries().firstWhere((e) => e.label == 'Shop');
    vault!.file.deleteEntry(e);
    expect((await send(req('find')))['entries'], isEmpty);
  });

  Map<String, Object?> typed(String type, String user, String password, {String url = 'https://shop.example', String? entry}) =>
      {...req(type, url: url, entry: entry), 'user': user, 'password': password};

  test('a login to save is only shown, never written', () async {
    await allow();
    final before = vault!.rootGroup.getAllEntries().length;
    expect(await send(typed('save', ' new@x.cl ', 'pw ñ"<', url: 'https://www.other.example:8443/path?secret=1')), {'status': 'ok'});
    final login = offered.single;
    expect((login.url, login.site, login.userName, login.password, login.browser, login.entry),
        ('https://www.other.example:8443', 'other.example', 'new@x.cl', 'pw ñ"<', 'Chrome', null));
    expect(vault!.rootGroup.getAllEntries().length, before);
    expect(vault!.hasUnsavedChanges, isTrue, reason: 'only from setUp');
    free = false;
    expect(await send(typed('save', 'a', 'b')), {'status': 'busy'});
    expect(offered, hasLength(1));
  });

  test('only an entry of the same site can be updated', () async {
    await allow();
    final id = ((await send(req('find')))['entries'] as List).single['id'] as String;
    expect(await send(typed('save', 'me', 'x', entry: id, url: 'https://evil.example')), {'status': 'error'});
    expect(await send(typed('save', 'me', 'x', entry: 'nope')), {'status': 'error'});
    expect(offered, isEmpty);
    expect(await send(typed('save', 'me', 'x', entry: id)), {'status': 'ok'});
    expect(offered.single.entry!.label, 'Shop');
  });

  test('knows whether a typed login is already saved', () async {
    await allow();
    Future<Object?> saved(String user, String password, {String url = 'https://shop.example'}) async =>
        (await send(typed('check', user, password, url: url)))['saved'];
    expect(await saved('ME', 'shop-pw'), isTrue);
    expect(await saved('', 'shop-pw'), isTrue);
    expect(await saved('me', 'other'), isFalse);
    expect(await saved('you', 'shop-pw'), isFalse);
    expect(await saved('me', 'shop-pw', url: 'https://evil.example'), isFalse);
  });

  test('saving needs permission, an open vault and a real login', () async {
    expect(await send(typed('save', 'a', 'b')), {'status': 'approvalNeeded'});
    expect(await send(typed('check', 'a', 'b')), {'status': 'approvalNeeded'});
    answer.complete(true);
    await pumpEventQueue();
    for (final bad in [
      typed('save', 'a', ''),
      typed('save', 'a', 'x\u0001'),
      typed('save', 'a\nb', 'x'),
      typed('save', 'a', 'x' * 1001),
      typed('save', 'a', 'x', url: 'file:///c:/x'),
      typed('save', 'a', 'x', url: 'https://'),
      req('save'),
    ]) {
      expect(await send(bad), {'status': 'error'}, reason: '$bad');
    }
    vault = null;
    expect(await send(typed('save', 'a', 'b')), {'status': 'locked'});
    expect(offered, isEmpty);
  });

  test('broken messages get an error', () async {
    for (final m in ['', 'x', '[]', '{}', '{"type":"find"}', '{"type":"find","token":"short"}', '{"type":5,"token":"${'a' * 64}"}']) {
      final status = (jsonDecode(await link.handle(m)) as Map)['status'];
      expect(status, anyOf('error', 'approvalNeeded'));
    }
  });
}
