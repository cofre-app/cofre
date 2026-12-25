import 'package:kdbx/kdbx.dart';

import 'entry_view.dart';

/// The editable copy of an entry that the editor works on. Nothing touches
/// the vault until [applyTo] runs, so Cancel is always safe, and all the
/// changes of one edit land together as one history version.
class EntryDraft {
  EntryDraft({
    this.title = '',
    this.userName = '',
    this.password = '',
    this.url = '',
    this.notes = '',
    required this.folder,
    List<DraftField>? fields,
  }) : fields = fields ?? [];

  factory EntryDraft.fromEntry(KdbxEntry entry) {
    final v = EntryView(entry);
    return EntryDraft(
      title: entry.getString(KdbxKeyCommon.TITLE)?.getText() ?? '',
      userName: v.userName,
      password: v.password,
      url: v.url,
      notes: v.notes,
      folder: entry.parent!,
      fields: [for (final f in v.customFields) DraftField(f.name, f.value, f.hidden)],
    );
  }

  String title;
  String userName;
  String password;
  String url;
  String notes;
  KdbxGroup folder;
  List<DraftField> fields;

  static final notesKey = KdbxKey('Notes');

  /// Names that clash with the standard fields or each other, or are empty.
  DraftProblem? validate() {
    final seen = <String>{};
    for (final f in fields) {
      final name = f.name.trim();
      if (name.isEmpty) return const DraftProblem(DraftProblemKind.missingName);
      final lower = name.toLowerCase();
      if (const {'title', 'username', 'password', 'url', 'notes'}.contains(lower)) {
        return DraftProblem(DraftProblemKind.standardName, name);
      }
      if (!seen.add(lower)) return DraftProblem(DraftProblemKind.duplicate, name);
    }
    return null;
  }

  /// Creates a new entry in [folder] with this draft's values.
  KdbxEntry createIn(KdbxFile file) {
    final entry = KdbxEntry.create(file, folder);
    folder.addEntry(entry);
    _write(entry);
    return entry;
  }

  /// Writes the draft into [entry]. Returns false when nothing changed.
  bool applyTo(KdbxEntry entry, KdbxFile file) {
    final before = EntryDraft.fromEntry(entry);
    if (before.sameAs(this)) return false;
    _write(entry);
    if (!identical(entry.parent, folder)) file.move(entry, folder);
    return true;
  }

  void _write(KdbxEntry entry) {
    void put(KdbxKey key, String value, {bool protect = false}) {
      final current = entry.getString(key);
      if ((current?.getText() ?? '') == value && (current is ProtectedValue) == protect) return;
      entry.setString(key, protect ? ProtectedValue.fromString(value) : PlainValue(value));
    }

    put(KdbxKeyCommon.TITLE, title.trim());
    put(KdbxKeyCommon.USER_NAME, userName);
    put(KdbxKeyCommon.PASSWORD, password, protect: true);
    put(KdbxKeyCommon.URL, url.trim());
    put(notesKey, notes);

    final standard = {KdbxKeyCommon.TITLE, KdbxKeyCommon.USER_NAME, KdbxKeyCommon.PASSWORD, KdbxKeyCommon.URL, notesKey};
    final keep = {for (final f in fields) KdbxKey(f.name.trim())};
    for (final key in entry.stringEntries.map((e) => e.key).toList()) {
      if (!standard.contains(key) && !keep.contains(key)) entry.removeString(key);
    }
    for (final f in fields) {
      put(KdbxKey(f.name.trim()), f.value, protect: f.hidden);
    }
  }

  bool sameAs(EntryDraft o) =>
      title.trim() == o.title.trim() &&
      userName == o.userName &&
      password == o.password &&
      url.trim() == o.url.trim() &&
      notes == o.notes &&
      identical(folder, o.folder) &&
      fields.length == o.fields.length &&
      [for (var i = 0; i < fields.length; i++) fields[i].sameAs(o.fields[i])].every((x) => x);
}

class DraftField {
  DraftField(this.name, this.value, this.hidden);
  String name;
  String value;
  bool hidden;

  bool sameAs(DraftField o) => name.trim() == o.name.trim() && value == o.value && hidden == o.hidden;
}

enum DraftProblemKind { missingName, standardName, duplicate }

/// What is wrong with a draft's custom fields; the screens word it.
class DraftProblem {
  const DraftProblem(this.kind, [this.name = '']);
  final DraftProblemKind kind;
  final String name;
}
