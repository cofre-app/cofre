import 'package:kdbx/kdbx.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../app/password_tools.dart';
import '../app/theme.dart';
import '../vault/entry_draft.dart';
import '../vault/entry_view.dart';
import 'generator_dialog.dart';

/// Edits one entry, or creates a new one when [entry] is null.
/// [onSave] applies and saves the draft; it returns true when that worked.
class EntryEditorScreen extends StatefulWidget {
  const EntryEditorScreen({
    super.key,
    required this.draft,
    required this.folders,
    required this.onSave,
    this.entry,
    this.original,
    this.note,
    this.onCopy,
  });

  final EntryDraft draft;

  /// What counts as unchanged, when [draft] already holds changes to save.
  final EntryDraft? original;

  /// Shown at the top, for example where the filled in values came from.
  final String? note;
  final KdbxEntry? entry;
  final List<FolderChoice> folders;
  final Future<bool> Function(EntryDraft draft) onSave;
  final Future<void> Function(String label, String value)? onCopy;

  @override
  State<EntryEditorScreen> createState() => _EntryEditorScreenState();
}

class FolderChoice {
  FolderChoice(this.group, this.label);
  final KdbxGroup group;
  final String label;
}

class _FieldControllers {
  _FieldControllers(DraftField f)
      : name = TextEditingController(text: f.name),
        value = TextEditingController(text: f.value),
        hidden = f.hidden;
  final TextEditingController name;
  final TextEditingController value;
  bool hidden;

  void dispose() {
    name.dispose();
    value.dispose();
  }
}

class _EntryEditorScreenState extends State<EntryEditorScreen> {
  late final EntryDraft _original = widget.original ?? widget.draft;
  final _title = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  final _url = TextEditingController();
  final _notes = TextEditingController();
  late KdbxGroup _folder;
  final _fields = <_FieldControllers>[];
  bool _showPassword = false;
  bool _saving = false;
  String? _error;
  String? _restoredFrom;

  bool get _isNew => widget.entry == null;

  @override
  void initState() {
    super.initState();
    _load(widget.draft);
    _password.addListener(() => setState(() {}));
  }

  void _load(EntryDraft d) {
    _title.text = d.title;
    _user.text = d.userName;
    _password.text = d.password;
    _url.text = d.url;
    _notes.text = d.notes;
    _folder = d.folder;
    for (final f in _fields) {
      f.dispose();
    }
    _fields
      ..clear()
      ..addAll(d.fields.map(_FieldControllers.new));
  }

  @override
  void dispose() {
    for (final c in [_title, _user, _password, _url, _notes]) {
      c.dispose();
    }
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  EntryDraft get _draft => EntryDraft(
        title: _title.text,
        userName: _user.text,
        password: _password.text,
        url: _url.text,
        notes: _notes.text,
        folder: _folder,
        fields: [for (final f in _fields) DraftField(f.name.text, f.value.text, f.hidden)],
      );

  bool get _changed => !_draft.sameAs(_original);

  Future<void> _save() async {
    final draft = _draft;
    if (draft.title.trim().isEmpty) {
      setState(() => _error = Strings.of(context).giveTitle);
      return;
    }
    final problem = draft.validate();
    if (problem != null) {
      setState(() => _error = Strings.of(context).draftProblem(problem));
      return;
    }
    if (!_isNew && !_changed) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await widget.onSave(draft);
    // Not on top any more: the vault was locked meanwhile, which closed this.
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _saving = false);
    }
  }

  Future<void> _leave() async {
    if (!_changed || await _confirmDiscard()) {
      if (mounted) Navigator.pop(context);
    }
  }

  Future<bool> _confirmDiscard() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(Strings.of(context).discardTitle),
        content: Text(Strings.of(context).discardBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(Strings.of(context).keepEditing)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(Strings.of(context).discard)),
        ],
      ),
    );
    return yes ?? false;
  }

  Future<void> _generate() async {
    final pw = await showGeneratorDialog(
      context,
      onCopy: widget.onCopy == null ? null : (v) => widget.onCopy!(Strings.of(context).password, v),
    );
    if (pw != null) {
      _password.text = pw;
      setState(() => _showPassword = true);
    }
  }

  void _restore(KdbxEntry revision) {
    final d = EntryDraft.fromEntry(revision)..folder = _folder;
    setState(() {
      _load(d);
      _restoredFrom = _when(context, revision);
      _showPassword = false;
    });
  }

  static String _when(BuildContext context, KdbxEntry e) =>
      Strings.of(context).date(e.times.lastModificationTime.get()?.toLocal());

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _leave();
      },
      child: Scaffold(
        body: Column(children: [
          _header(),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _form()),
              if (!_isNew) ...[
                const VerticalDivider(width: 1),
                SizedBox(width: 340, child: _history()),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _header() => Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(children: [
          TextButton.icon(
            onPressed: _saving ? null : _leave,
            icon: const Icon(Icons.arrow_back, size: 18),
            label: Text(Strings.of(context).backToEntries),
          ),
          const SizedBox(width: 8),
          Text(_isNew ? Strings.of(context).newEntry : Strings.of(context).editEntry, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const Spacer(),
          OutlinedButton(onPressed: _saving ? null : _leave, child: Text(Strings.of(context).cancel)),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(Strings.of(context).save),
          ),
        ]),
      );

  Widget _labelled(String label, Widget field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          field,
        ],
      );

  Widget _form() {
    final strength = Strength.fromBits(estimateBits(_password.text));
    return ListView(padding: const EdgeInsets.fromLTRB(32, 24, 32, 32), children: [
      if (widget.note != null) _banner(widget.note!),
      if (_restoredFrom != null)
        _banner(Strings.of(context).loadedVersion(_restoredFrom!)),
      if (_error != null) _banner(_error!, error: true),
      _labelled(Strings.of(context).title, TextField(controller: _title, autofocus: _isNew, onChanged: (_) => setState(() {}))),
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _labelled(Strings.of(context).userName, TextField(controller: _user, onChanged: (_) => setState(() {})))),
        const SizedBox(width: 20),
        Expanded(
          child: _labelled(
            Strings.of(context).folder,
            DropdownButtonFormField<KdbxGroup>(
              initialValue: _folder,
              isExpanded: true,
              items: [
                for (final f in widget.folders) DropdownMenuItem(value: f.group, child: Text(f.label, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (g) => setState(() => _folder = g ?? _folder),
            ),
          ),
        ),
      ]),
      const SizedBox(height: 16),
      _labelled(
        Strings.of(context).password,
        Row(children: [
          Expanded(
            child: TextField(
              controller: _password,
              obscureText: !_showPassword,
              enableSuggestions: false,
              autocorrect: false,
              style: const TextStyle(fontFamily: 'Consolas'),
              decoration: InputDecoration(
                suffixIcon: IconButton(
                  tooltip: _showPassword ? Strings.of(context).hidePassword : Strings.of(context).showPassword,
                  icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                  onPressed: () => setState(() => _showPassword = !_showPassword),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: _generate,
            child: Text(Strings.of(context).generate),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      StrengthBar(
        strength: strength,
        detail: _password.text.isEmpty ? null : Strings.of(context).characters(_password.text.length),
      ),
      const SizedBox(height: 16),
      _labelled(Strings.of(context).website, TextField(controller: _url, onChanged: (_) => setState(() {}))),
      const SizedBox(height: 16),
      _labelled(Strings.of(context).notes, TextField(controller: _notes, minLines: 3, maxLines: 8, onChanged: (_) => setState(() {}))),
      const SizedBox(height: 20),
      _customFields(),
    ]);
  }

  Widget _banner(String text, {bool error = false}) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: error ? const Color(0xFFFBEBEB) : AppColors.accentSoft,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text, style: TextStyle(color: error ? const Color(0xFF912018) : AppColors.accentDark)),
      );

  Widget _customFields() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(Strings.of(context).customFields, style: TextStyle(fontWeight: FontWeight.w500)),
          const SizedBox(height: 10),
          for (final f in _fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                SizedBox(
                  width: 160,
                  child: TextField(
                    controller: f.name,
                    decoration: InputDecoration(hintText: Strings.of(context).fieldName),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: f.value,
                    obscureText: f.hidden,
                    decoration: InputDecoration(hintText: Strings.of(context).fieldValue),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Checkbox(value: f.hidden, onChanged: (v) => setState(() => f.hidden = v ?? false)),
                Text(Strings.of(context).hidden),
                IconButton(
                  tooltip: Strings.of(context).removeField,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() {
                    _fields.remove(f);
                    f.dispose();
                  }),
                ),
              ]),
            ),
          OutlinedButton(
            onPressed: () => setState(() => _fields.add(_FieldControllers(DraftField('', '', false)))),
            child: Text(Strings.of(context).addField),
          ),
        ]),
      );

  Widget _history() {
    final entry = widget.entry!;
    final versions = entry.history.reversed.toList(); // newest first
    return ColoredBox(
      color: AppColors.surface,
      child: ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 24), children: [
        Text(Strings.of(context).history, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
          Strings.of(context).historyIntro(_historyLimit(entry)),
          style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.4),
        ),
        const SizedBox(height: 12),
        if (versions.isEmpty)
          Text(Strings.of(context).noEarlierVersions, style: TextStyle(color: AppColors.muted)),
        for (var i = 0; i < versions.length; i++)
          _versionCard(versions[i], i == 0 ? entry : versions[i - 1]),
      ]),
    );
  }

  static int? _historyLimit(KdbxEntry e) {
    final n = e.file.body.meta.historyMaxItems.get();
    return n == null || n < 0 ? null : n;
  }

  Widget _versionCard(KdbxEntry version, KdbxEntry next) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_when(context, version), style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(Strings.of(context).describeChange(changedFields(version, next)), style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(height: 8),
          Row(children: [
            OutlinedButton(onPressed: () => _view(version), child: Text(Strings.of(context).view)),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: _saving ? null : () => _restore(version), child: Text(Strings.of(context).restore)),
          ]),
        ]),
      );

  Future<void> _view(KdbxEntry version) async {
    final v = EntryView(version);
    var reveal = false;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(Strings.of(context).versionFrom(_when(context, version))),
          content: SizedBox(
            width: 460,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (label, value) in [
                (Strings.of(context).title, v.title),
                (Strings.of(context).userName, v.userName),
                (Strings.of(context).password, reveal ? v.password : '•' * 12),
                (Strings.of(context).website, v.url),
                (Strings.of(context).notes, v.notes),
                for (final f in v.customFields) (f.name, f.hidden && !reveal ? '•' * 8 : f.value),
              ])
                if (value.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                      SelectableText(value),
                    ]),
                  ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => set(() => reveal = !reveal), child: Text(reveal ? Strings.of(context).hidePasswords : Strings.of(context).showPasswords)),
            FilledButton(onPressed: () => Navigator.pop(c), child: Text(Strings.of(context).close)),
          ],
        ),
      ),
    );
  }
}

/// What differs between a history [version] and the [next] state after it.
List<EntryField> changedFields(KdbxEntry version, KdbxEntry next) {
  final a = EntryView(version), b = EntryView(next);
  return [
    if (a.title != b.title) EntryField.title,
    if (a.userName != b.userName) EntryField.userName,
    if (a.password != b.password) EntryField.password,
    if (a.url != b.url) EntryField.website,
    if (a.notes != b.notes) EntryField.notes,
    if (!_sameFields(a.customFields, b.customFields)) EntryField.customFields,
  ];
}

bool _sameFields(List<CustomField> a, List<CustomField> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].name != b[i].name || a[i].value != b[i].value || a[i].hidden != b[i].hidden) return false;
  }
  return true;
}
