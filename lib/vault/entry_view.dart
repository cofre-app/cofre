import 'package:kdbx/kdbx.dart';

/// Read-only helpers that turn library objects into what the screens show.
class EntryView {
  EntryView(this.entry);

  final KdbxEntry entry;

  static final _notes = KdbxKey('Notes');
  static final _standard = {
    KdbxKeyCommon.TITLE,
    KdbxKeyCommon.USER_NAME,
    KdbxKeyCommon.PASSWORD,
    KdbxKeyCommon.URL,
    _notes,
  };

  String _text(KdbxKey key) => entry.getString(key)?.getText() ?? '';

  /// The title, or '' when there is none (screens show "(no title)").
  String get title => _text(KdbxKeyCommon.TITLE).trim();

  String get userName => _text(KdbxKeyCommon.USER_NAME);
  String get password => _text(KdbxKeyCommon.PASSWORD);
  String get url => _text(KdbxKeyCommon.URL);
  String get notes => _text(_notes);

  String get folderName => entry.parent?.name.get() ?? '';

  DateTime? get modified => entry.times.lastModificationTime.get();

  int get historyCount => entry.history.length;

  /// Extra fields the user added, in file order.
  List<CustomField> get customFields => [
        for (final e in entry.stringEntries)
          if (!_standard.contains(e.key))
            CustomField(e.key.key, e.value?.getText() ?? '', e.value is ProtectedValue),
      ];

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) ||
        userName.toLowerCase().contains(q) ||
        url.toLowerCase().contains(q) ||
        notes.toLowerCase().contains(q);
  }
}

class CustomField {
  CustomField(this.name, this.value, this.hidden);
  final String name;
  final String value;
  final bool hidden;
}
