import 'package:flutter_test/flutter_test.dart';
import 'package:kdbx/kdbx.dart';
import 'package:xml/xml.dart';

/// Things found by checking a copy of a real KeePass vault.
void main() {
  test('an empty protected password stays protected after saving', () async {
    final creds = Credentials(ProtectedValue.fromString('pw'));
    final file = KdbxFormat().create(creds, 'v');
    final root = file.body.rootGroup;
    KdbxEntry add(String title, String password) {
      final e = KdbxEntry.create(file, root);
      root.addEntry(e);
      e.setString(KdbxKeyCommon.TITLE, PlainValue(title));
      e.setString(KdbxKeyCommon.PASSWORD, ProtectedValue.fromString(password));
      return e;
    }

    add('Empty', '');
    add('After', 'still-readable'); // the next protected value must decrypt fine

    // Save twice, as KeePass then our app would.
    var bytes = await file.save();
    for (var round = 0; round < 2; round++) {
      XmlDocument? xml;
      KdbxFormat.debugCaptureXml = (d, _) => xml = d;
      final again = await KdbxFormat().read(bytes, creds);
      KdbxFormat.debugCaptureXml = null;

      String? passwordOf(String title) => again.body.rootGroup
          .getAllEntries()
          .firstWhere((e) => e.getString(KdbxKeyCommon.TITLE)?.getText() == title)
          .getString(KdbxKeyCommon.PASSWORD)
          ?.getText();
      final empty = again.body.rootGroup
          .getAllEntries()
          .firstWhere((e) => e.getString(KdbxKeyCommon.TITLE)?.getText() == 'Empty');
      expect(empty.getString(KdbxKeyCommon.PASSWORD), isA<ProtectedValue>());
      expect(passwordOf('Empty'), '');
      expect(passwordOf('After'), 'still-readable');

      final values = xml!.findAllElements('String')
          .where((s) => s.getElement('Key')?.innerText == 'Password')
          .map((s) => s.getElement('Value')!);
      expect(values.every((v) => v.getAttribute('Protected') == 'True'), isTrue);

      bytes = await again.save();
    }
  });
}
