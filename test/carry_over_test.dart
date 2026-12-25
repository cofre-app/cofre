import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pass/app/carry_over.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('pass_carry'));
  tearDown(() => dir.delete(recursive: true));

  test('settings and backups follow the app to its new name, once', () async {
    final from = Directory(p.join(dir.path, 'old'));
    final to = Directory(p.join(dir.path, 'new'));
    await Directory(p.join(from.path, 'backups', 'Vault')).create(recursive: true);
    final settings = File(p.join(from.path, 'settings.json'));
    await settings.writeAsString('old');
    await File(p.join(from.path, 'backups', 'Vault', 'a.kdbx')).writeAsString('backup');
    await to.create(); // path_provider creates it empty

    await carryOverData(from, to);
    expect(await File(p.join(to.path, 'settings.json')).readAsString(), 'old');
    expect(await File(p.join(to.path, 'backups', 'Vault', 'a.kdbx')).readAsString(), 'backup');
    expect(await settings.exists(), isTrue);

    await File(p.join(to.path, 'settings.json')).writeAsString('new');
    await carryOverData(from, to);
    expect(await File(p.join(to.path, 'settings.json')).readAsString(), 'new');
  });

  test('nothing to carry over is fine', () async {
    await carryOverData(Directory(p.join(dir.path, 'none')), Directory(p.join(dir.path, 'new')));
  });
}
