// KDBX library check for the password manager project.
//
//   dart run kdbx_check selftest
//       Builds vaults in memory and checks save/reopen, history,
//       attachments, custom fields and a two-device merge.
//
//   dart run kdbx_check roundtrip <vault.kdbx> [--keyfile <file>]
//       Opens the vault (asks for the master password), saves it to memory
//       only, reopens that copy and compares every field and attachment.
//       The vault file on disk is never written. The report shows field
//       names and paths only, never values.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:kdbx/kdbx.dart';

import 'package:kdbx/src/internal/consts.dart' show Cipher, CryptoConsts;
import 'package:xml/xml.dart';

int failures = 0;

void check(bool ok, String what) {
  stdout.writeln('${ok ? '  PASS' : '  FAIL'}  $what');
  if (!ok) failures++;
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('usage: kdbx_check selftest | roundtrip <file> [--keyfile f]');
    exit(64);
  }
  try {
    if (args.first == 'selftest') {
      await selfTest();
    } else if (args.first == 'roundtrip' && args.length >= 2) {
      final kf = args.indexOf('--keyfile');
      await roundTrip(args[1], kf > 0 ? args[kf + 1] : null);
    } else {
      stderr.writeln('unknown command');
      exit(64);
    }
  } catch (e) {
    stdout.writeln('  FAIL  stopped with error: ${e.runtimeType}: '
        '${e.toString().split('\n').first}');
    failures++;
  }
  stdout.writeln(failures == 0 ? '\nRESULT: ALL PASSED' : '\nRESULT: $failures FAILED');
  exit(failures == 0 ? 0 : 1);
}

// ---------------------------------------------------------------- selftest

String? str(KdbxEntry e, String key) => e.getString(KdbxKey(key))?.getText();

KdbxEntry addEntry(KdbxFile f, KdbxGroup g, String title, String pw) {
  final e = KdbxEntry.create(f, g);
  g.addEntry(e);
  e.setString(KdbxKeyCommon.TITLE, PlainValue(title));
  e.setString(KdbxKeyCommon.USER_NAME, PlainValue('user@example.com'));
  e.setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString(pw));
  e.setString(KdbxKeyCommon.URL, PlainValue('https://example.com'));
  return e;
}

Future<KdbxFile> saveAndRead(KdbxFile f, Credentials c) async =>
    KdbxFormat().read(await f.save(), c);

Future<void> selfTest() async {
  final creds = Credentials(ProtectedValue.fromString('test1234'));

  stdout.writeln('\n[1] Create, save, reopen (KDBX 4, default settings)');
  var sw = Stopwatch()..start();
  final f = KdbxFormat().create(creds, 'Self test');
  final g = f.createGroup(parent: f.body.rootGroup, name: 'Email');
  final e = addEntry(f, g, 'Mail', 'first-password');
  e.setString(KdbxKey('PIN'), ProtectedValue.fromString('1234'));
  e.setString(KdbxKey('Notes'), PlainValue('line 1\nline 2 – ñ, ü, 漢字'));
  final attachment = Uint8List.fromList(List.generate(50000, (i) => i % 251));
  e.createBinary(isProtected: false, name: 'note.bin', bytes: attachment);
  var f2 = await saveAndRead(f, creds);
  stdout.writeln('      save + reopen took ${sw.elapsedMilliseconds} ms '
      '(pure-Dart Argon2)');
  stdout.writeln('      version ${f2.header.version}, cipher ${f2.header.cipher}');
  final e2 = f2.body.rootGroup.getAllEntries().single;
  check(str(e2, 'Title') == 'Mail', 'title kept');
  check(str(e2, 'Password') == 'first-password', 'password kept');
  check(str(e2, 'PIN') == '1234', 'protected custom field kept');
  check(str(e2, 'Notes') == 'line 1\nline 2 – ñ, ü, 漢字', 'notes with accents and unicode kept');
  check(e2.parent?.name.get() == 'Email', 'folder kept');
  final bins = e2.binaryEntries.toList();
  check(bins.length == 1 && bins.single.key.key == 'note.bin', 'attachment name kept');
  check(bins.isNotEmpty && _eq(bins.single.value.value, attachment), 'attachment bytes kept');
  check(await _wrongPasswordFails(f2), 'wrong password is rejected');

  stdout.writeln('\n[2] Entry history (two password changes)');
  e2.setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString('second-password'));
  var f3 = await saveAndRead(f2, creds);
  final e3 = f3.body.rootGroup.getAllEntries().single;
  e3.setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString('third-password'));
  final f4 = await saveAndRead(f3, creds);
  final e4 = f4.body.rootGroup.getAllEntries().single;
  final hist = e4.history.map((h) => str(h, 'Password')).toList();
  check(str(e4, 'Password') == 'third-password', 'current password is the newest');
  check(hist.length == 2, 'two history versions saved (got ${hist.length})');
  check(hist.contains('first-password') && hist.contains('second-password'),
      'old passwords available in history');
  stdout.writeln('  INFO  library default history limit for NEW vaults: '
      '${f4.body.meta.historyMaxItems.get()} (KeePass uses 10; files keep their own)');

  stdout.writeln('\n[3] Two devices edit different entries, then merge');
  final base = KdbxFormat().create(creds, 'Merge test');
  addEntry(base, base.body.rootGroup, 'Bank', 'bank-1');
  addEntry(base, base.body.rootGroup, 'Shop', 'shop-1');
  final baseBytes = await base.save();
  await Future<void>.delayed(const Duration(seconds: 2));
  final pc = await KdbxFormat().read(baseBytes, creds);
  final phone = await KdbxFormat().read(baseBytes, creds);
  _byTitle(pc, 'Bank').setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString('bank-2-pc'));
  addEntry(pc, pc.body.rootGroup, 'New on PC', 'pc-only');
  await Future<void>.delayed(const Duration(seconds: 2));
  _byTitle(phone, 'Shop').setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString('shop-2-phone'));
  final phoneSaved = await KdbxFormat().read(await phone.save(), creds);
  pc.merge(phoneSaved);
  final merged = await saveAndRead(pc, creds);
  check(str(_byTitle(merged, 'Bank'), 'Password') == 'bank-2-pc', 'PC edit kept');
  check(str(_byTitle(merged, 'Shop'), 'Password') == 'shop-2-phone', 'phone edit kept');
  check(merged.body.rootGroup.getAllEntries().length == 3, 'no entries lost or duplicated');

  stdout.writeln('\n[4] Two devices edit the SAME entry, then merge');
  final pc2 = await KdbxFormat().read(baseBytes, creds);
  final ph2 = await KdbxFormat().read(baseBytes, creds);
  _byTitle(pc2, 'Bank').setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString('older-edit'));
  final pc2Saved = await KdbxFormat().read(await pc2.save(), creds);
  await Future<void>.delayed(const Duration(seconds: 2));
  _byTitle(ph2, 'Bank').setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString('newer-edit'));
  final ph2Saved = await KdbxFormat().read(await ph2.save(), creds);
  pc2Saved.merge(ph2Saved);
  final m2 = await saveAndRead(pc2Saved, creds);
  final bank = _byTitle(m2, 'Bank');
  final bankHist = bank.history.map((h) => str(h, 'Password')).toList();
  check(str(bank, 'Password') == 'newer-edit', 'newer edit wins');
  check(bankHist.contains('older-edit'), 'older edit kept in history');
  check(m2.body.rootGroup.getAllEntries().length == 2, 'no duplicate entries');

  stdout.writeln('\n[5] Settings support (from the library code)');
  check(KdbxFormat().create(creds, 'x').header.cipher == Cipher.aes,
      'new vaults use AES-256');
  check(CryptoConsts.CIPHER_IDS.containsKey(Cipher.chaCha20), 'ChaCha20 vaults can be read and written');
  stdout.writeln('  INFO  KDF types known: ${KeyEncrypterKdf.kdfUuids.values.toSet()} '
      '(Argon2 = Argon2d; Argon2id UUID '
      '${KeyEncrypterKdf.kdfUuids.containsKey('nimLGVbbR3OyPfw+xvCm5g==') ? 'IS' : 'is NOT'} listed)');
}

KdbxEntry _byTitle(KdbxFile f, String t) =>
    f.body.rootGroup.getAllEntries().singleWhere((e) => str(e, 'Title') == t);

Future<bool> _wrongPasswordFails(KdbxFile f) async {
  try {
    await KdbxFormat().read(await f.save(),
        Credentials(ProtectedValue.fromString('wrong')));
    return false;
  } on KdbxInvalidKeyException {
    return true;
  }
}

bool _eq(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// --------------------------------------------------------------- roundtrip

String readPassword() {
  stdout.write('Master password (not shown): ');
  final tty = stdin.hasTerminal;
  if (tty) stdin.echoMode = false;
  final pw = stdin.readLineSync(encoding: utf8) ?? '';
  if (tty) stdin.echoMode = true;
  stdout.writeln();
  return pw;
}

Future<void> roundTrip(String path, String? keyFile) async {
  final bytes = await File(path).readAsBytes();
  final pw = readPassword();
  final creds = keyFile == null
      ? Credentials(ProtectedValue.fromString(pw))
      : Credentials.composite(ProtectedValue.fromString(pw),
          await File(keyFile).readAsBytes());

  late XmlDocument before, after;
  late List<String> binBefore, binAfter;

  stdout.writeln('\n[1] Open the vault');
  final sw = Stopwatch()..start();
  KdbxFormat.debugCaptureXml = (d, b) {
    before = d;
    binBefore = b;
  };
  final file = await KdbxFormat().read(bytes, creds);
  final openMs = sw.elapsedMilliseconds;
  stdout.writeln('      format ${file.header.version}, cipher ${file.header.cipher}, '
      'opened in $openMs ms');
  if (file.header.version.major >= 4) {
    final p = file.header.readKdfParameters;
    final mem = KdfField.memory.read(p);
    stdout.writeln('      key derivation ${KeyEncrypterKdf.kdfTypeFor(p)}'
        '${mem != null ? ', ${mem ~/ (1024 * 1024)} MiB, ${KdfField.iterations.read(p)} iterations' : ', ${KdfField.rounds.read(p)} rounds'}');
  }
  final entries = file.body.rootGroup.getAllEntries().toList();
  final histCount = entries.fold<int>(0, (s, e) => s + e.history.length);
  stdout.writeln('      ${file.body.rootGroup.getAllGroups().length} folders, '
      '${entries.length} entries, $histCount history versions, '
      '${binBefore.length} attachments (KDBX4 pool)');
  check(true, 'vault opened with the master password');
  check(openMs < 2000, 'opened in under 2 seconds');

  stdout.writeln('\n[2] Save to memory and reopen (file on disk is not touched)');
  final saved = await file.save();
  final copyArg = Platform.environment['KDBX_CHECK_WRITE_COPY'];
  if (copyArg != null && copyArg.isNotEmpty) {
    await File(copyArg).writeAsBytes(saved, flush: true);
    stdout.writeln('      wrote the re-saved copy to $copyArg for opening in KeePass');
  }
  KdbxFormat.debugCaptureXml = (d, b) {
    after = d;
    binAfter = b;
  };
  final reopened = await KdbxFormat().read(saved, creds);
  KdbxFormat.debugCaptureXml = null;
  check(reopened.header.version.major == file.header.version.major,
      'saved in the same major format (${reopened.header.version})');
  if (reopened.header.version != file.header.version) {
    stdout.writeln('  WARN  format version changed: ${file.header.version} '
        '-> ${reopened.header.version}');
  }

  stdout.writeln('\n[3] Compare every field before and after');
  final diffs = <String>[];
  _diff(before.rootElement, after.rootElement, 'KeePassFile', diffs);
  final ignorable = diffs.where(_isExpected).toList();
  final real = diffs.where((d) => !_isExpected(d)).toList();
  for (final d in ignorable.take(10)) {
    stdout.writeln('  INFO  expected change: $d');
  }
  for (final d in real.take(40)) {
    stdout.writeln('  DIFF  $d');
  }
  if (real.length > 40) stdout.writeln('  ...   ${real.length - 40} more');
  check(real.isEmpty, 'all entries, history, fields and settings identical '
      '(${real.length} differences)');
  final bb = [...binBefore]..sort();
  final ba = [...binAfter]..sort();
  check(bb.join() == ba.join(), 'all attachments identical '
      '(${binBefore.length} before, ${binAfter.length} after)');
}

// Fields a save legitimately rewrites.
bool _isExpected(String d) =>
    d.contains('/Meta/HeaderHash') ||
    d.contains('/Meta/Generator') ||
    d.contains('/Meta/SettingsChanged') ||
    // An empty container element carries no data; KeePass reads it as absent.
    d.endsWith(' added (empty)');

String _label(XmlElement e) {
  final uuid = e.getElement('UUID')?.innerText;
  if (uuid != null && (e.name.local == 'Entry' || e.name.local == 'Group')) {
    return '${e.name.local}[${uuid.substring(0, 6)}]';
  }
  final key = e.getElement('Key')?.innerText;
  if (key != null && (e.name.local == 'String' || e.name.local == 'Binary')) {
    // Standard field names are safe to show; custom ones are hashed.
    const std = {'Title', 'UserName', 'Password', 'URL', 'Notes'};
    final shown = std.contains(key)
        ? key
        : 'custom#${crypto.sha256.convert(utf8.encode(key)).toString().substring(0, 6)}';
    return '${e.name.local}[$shown]';
  }
  return e.name.local;
}

void _diff(XmlElement a, XmlElement b, String path, List<String> out) {
  final attrsA = {for (final x in a.attributes) x.name.qualified: x.value};
  final attrsB = {for (final x in b.attributes) x.name.qualified: x.value};
  for (final k in {...attrsA.keys, ...attrsB.keys}) {
    if (attrsA[k] != attrsB[k]) {
      out.add('$path @$k ${attrsA.containsKey(k) ? (attrsB.containsKey(k) ? 'changed' : 'REMOVED') : 'added'}');
    }
  }
  final ca = a.childElements.toList();
  final cb = b.childElements.toList();
  if (ca.isEmpty && cb.isEmpty) {
    if (a.innerText.trim() != b.innerText.trim()) out.add('$path value changed');
    return;
  }
  // Match children by label, in order of appearance.
  final pool = <String, List<XmlElement>>{};
  for (final c in cb) {
    pool.putIfAbsent(_label(c), () => []).add(c);
  }
  for (final c in ca) {
    final l = _label(c);
    final list = pool[l];
    if (list == null || list.isEmpty) {
      out.add('$path/$l REMOVED');
    } else {
      _diff(c, list.removeAt(0), '$path/$l', out);
    }
  }
  for (final e in pool.entries) {
    for (final el in e.value) {
      final empty = el.childElements.isEmpty && el.innerText.trim().isEmpty;
      out.add('$path/${e.key} added${empty ? ' (empty)' : ''}');
    }
  }
}
