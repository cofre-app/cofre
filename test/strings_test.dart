import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pass/l10n/strings.dart';

void main() {
  const en = EnStrings(), es = EsStrings();

  test('the right language is picked', () {
    expect(Strings.forLocale(const Locale('es', 'CL')), isA<EsStrings>());
    expect(Strings.forLocale(const Locale('en', 'US')), isA<EnStrings>());
    expect(Strings.forLocale(const Locale('fr')), isA<EnStrings>()); // others fall back to English
  });

  test('age labels', () {
    expect(en.shortAge(const Duration(days: 2)), '2d');
    expect(en.shortAge(const Duration(days: 21)), '3w');
    expect(en.shortAge(const Duration(days: 400)), '1y');
    expect(en.changedAgo(const Duration(seconds: 10)), 'changed just now');
    expect(es.shortAge(const Duration(days: 21)), '3 sem');
    expect(es.changedAgo(const Duration(days: 1)), 'modificada hace 1 día');
    expect(es.changedAgo(const Duration(days: 60)), 'modificada hace 2 meses');
  });

  test('history change descriptions', () {
    expect(en.describeChange([EntryField.password]), 'Password changed');
    expect(en.describeChange([EntryField.userName, EntryField.website]), 'User name and website changed');
    expect(en.describeChange([]), 'Saved with no field changes');
    expect(es.describeChange([EntryField.password]), 'Cambió la contraseña');
    expect(es.describeChange([EntryField.title, EntryField.userName, EntryField.notes]),
        'Cambios en: título, usuario y notas');
  });

  test('plurals and dates', () {
    expect(en.historyCount(1), 'History: 1 earlier version.');
    expect(es.historyCount(3), 'Historial: 3 versiones anteriores.');
    expect(es.date(DateTime(2026, 12, 5, 9, 7)), '5 dic 2026, 09:07');
    expect(en.date(null), 'unknown date');
  });
}
