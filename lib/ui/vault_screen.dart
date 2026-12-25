import 'dart:async';

import 'package:kdbx/kdbx.dart';
import 'package:path/path.dart' as p;
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../app/app_settings.dart';
import '../app/browser_link.dart';
import '../app/secure_clipboard.dart';
import '../app/theme.dart';
import '../vault/entry_draft.dart';
import '../vault/entry_view.dart';
import '../vault/folders.dart';
import '../vault/vault_repository.dart';
import 'entry_editor_screen.dart';
import 'settings_screen.dart';
import 'widgets.dart';

enum SaveStatus { saved, saving, unsaved }

/// Lets the app hand the open vault screen a login to save.
class VaultScreenController {
  bool Function(BrowserLogin login)? _offer;

  /// Opens the editor with [login] filled in. Returns false, and does nothing,
  /// when the user is in the middle of something else.
  bool offer(BrowserLogin login) => _offer?.call(login) ?? false;
}

/// The unlocked vault: folders, entries and the selected entry.
class VaultScreen extends StatefulWidget {
  const VaultScreen({
    super.key,
    required this.vault,
    required this.repository,
    required this.clipboard,
    required this.settings,
    required this.onLock,
    this.controller,
  });

  final VaultScreenController? controller;
  final OpenedVault vault;
  final VaultRepository repository;
  final SecureClipboard clipboard;
  final AppSettings settings;
  final VoidCallback onLock;

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _FolderRow {
  _FolderRow(this.group, this.depth);
  final KdbxGroup group;
  final int depth;
}

class _VaultScreenState extends State<VaultScreen> {
  KdbxGroup? _folder; // null = all entries
  bool _showingBin = false;
  String _query = '';
  KdbxEntry? _selected;

  KdbxGroup? get _bin => widget.vault.recycleBin;

  bool _inBin(KdbxGroup? g) {
    final bin = _bin;
    for (var x = g; x != null; x = x.parent) {
      if (identical(x, bin)) return true;
    }
    return false;
  }

  List<_FolderRow> get _folders {
    final rows = <_FolderRow>[];
    void walk(KdbxGroup g, int depth) {
      for (final child in g.groups) {
        if (identical(child, _bin)) continue;
        rows.add(_FolderRow(child, depth));
        walk(child, depth + 1);
      }
    }

    walk(widget.vault.rootGroup, 0);
    return rows;
  }

  List<KdbxEntry> get _allEntries =>
      widget.vault.rootGroup.getAllEntries().where((e) => !_inBin(e.parent)).toList();

  List<EntryView> get _visibleEntries {
    final Iterable<KdbxEntry> source;
    if (_showingBin) {
      source = _bin?.getAllEntries() ?? const [];
    } else if (_query.trim().isNotEmpty || _folder == null) {
      // Search always looks through every entry, like KeePass.
      source = _allEntries;
    } else {
      source = _folder!.entries;
    }
    final list = source.map(EntryView.new).where((e) => e.matches(_query)).toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return list;
  }

  SaveStatus get _status => _savingNow
      ? SaveStatus.saving
      : (widget.vault.hasUnsavedChanges ? SaveStatus.unsaved : SaveStatus.saved);
  bool _savingNow = false;

  // Copies of this vault made by a cloud sync service (see
  // VaultRepository.findConflictCopies), and the ones put off for now.
  List<String> _conflicts = const [];
  final _notNow = <String>{};
  bool _checkingConflicts = false;
  Timer? _conflictTimer;

  @override
  void initState() {
    super.initState();
    widget.controller?._offer = _offerLogin;
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkConflicts());
    // A sync service can make a copy at any time, not only when we save.
    _conflictTimer = Timer.periodic(const Duration(minutes: 2), (_) => _checkConflicts());
  }

  @override
  void dispose() {
    _conflictTimer?.cancel();
    if (widget.controller?._offer == _offerLogin) widget.controller?._offer = null;
    super.dispose();
  }

  Future<void> _checkConflicts() async {
    if (_checkingConflicts || _savingNow || !mounted) return;
    _checkingConflicts = true;
    try {
      final found = await widget.repository.findConflictCopies(widget.vault);
      if (mounted) setState(() => _conflicts = found);
    } finally {
      _checkingConflicts = false;
    }
  }

  List<String> get _offeredConflicts => _conflicts.where((c) => !_notNow.contains(c)).toList();

  Future<void> _combineConflicts() async {
    final copies = _offeredConflicts;
    final messenger = ScaffoldMessenger.of(context);
    final done = Strings.of(context).combinedCopies(copies.length);
    final ok = await _saveVault(() => widget.repository.combineConflictCopies(widget.vault, copies));
    if (!mounted) return;
    if (ok) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(behavior: SnackBarBehavior.floating, width: 460, content: Text(done)));
      setState(() => _selected = null); // its contents may have changed
    }
    await _checkConflicts();
  }

  Widget _conflictBanner(List<String> copies) => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        decoration: const BoxDecoration(
          color: Color(0xFFFFF6E5),
          border: Border(bottom: BorderSide(color: Color(0xFFF3D9A4))),
        ),
        child: Row(children: [
          const Icon(Icons.call_split, color: Color(0xFFB54708), size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              Strings.of(context).conflictCopies([for (final c in copies) p.basename(c)]),
              style: const TextStyle(color: Color(0xFF7A3E00), height: 1.35),
            ),
          ),
          const SizedBox(width: 12),
          TextButton(
            onPressed: _savingNow ? null : () => setState(() => _notNow.addAll(copies)),
            child: Text(Strings.of(context).notNow),
          ),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: _savingNow ? null : _combineConflicts,
            child: Text(Strings.of(context).combine),
          ),
        ]),
      );

  /// Saves the vault (or runs [action], which saves) and tells the user how
  /// it went. Returns true on success.
  Future<bool> _saveVault([Future<SaveResult> Function()? action]) async {
    setState(() => _savingNow = true);
    try {
      final result = await (action ?? () => widget.repository.save(widget.vault))();
      unawaited(Future<void>.delayed(Duration.zero, _checkConflicts)); // a save is a good moment to look
      if (!mounted) return true;
      final merged = result.mergedChanges;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 460,
          content: Text(merged == 0 ? Strings.of(context).saved : Strings.of(context).savedWithMerge),
        ));
      return true;
    } on SaveVaultException catch (e) {
      if (mounted) await _showSaveError(e);
      return false;
    } finally {
      if (mounted) setState(() => _savingNow = false);
    }
  }

  Future<void> _showSaveError(SaveVaultException e) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(Strings.of(context).couldntSave),
          content: SizedBox(
            width: 440,
            child: Text([
              Strings.of(context).saveError(e.error),
              if (e.keptCopyPath != null) Strings.of(context).keptCopyAt(e.keptCopyPath!),
            ].join('\n\n')),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(Strings.of(context).ok))],
        ),
      );

  List<FolderChoice> get _folderChoices => [
        FolderChoice(widget.vault.rootGroup, Strings.of(context).topLevel(widget.vault.rootGroup.name.get() ?? widget.vault.name)),
        for (final f in _folders) FolderChoice(f.group, '${'    ' * f.depth}${f.group.name.get() ?? ''}'),
      ];

  bool _offerLogin(BrowserLogin login) {
    // Not over an open editor, settings or a question: that could lose work.
    if (!mounted || _savingNow || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    unawaited(_openEditor(entry: login.entry, login: login));
    return true;
  }

  /// With a [login] from the browser, it is filled in for the user to check.
  Future<void> _openEditor({KdbxEntry? entry, BrowserLogin? login}) async {
    if (_savingNow) return;
    final folder = entry?.parent ?? (_showingBin ? null : _folder) ?? _folders.firstOrNull?.group ?? widget.vault.rootGroup;
    EntryDraft start() => entry == null ? EntryDraft(folder: folder) : EntryDraft.fromEntry(entry);
    final draft = start();
    if (login != null) {
      draft.password = login.password;
      if (entry == null) {
        draft
          ..title = login.site
          ..url = login.url;
      }
      if (draft.userName.isEmpty) draft.userName = login.userName;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => EntryEditorScreen(
        draft: draft,
        original: login == null ? null : start(),
        note: login == null ? null : Strings.of(context).loginFromBrowser(login.browser, login.site, isNew: entry == null),
        entry: entry,
        folders: _folderChoices,
        onCopy: _copy,
        onSave: (d) async {
          final target = entry ?? d.createIn(widget.vault.file);
          if (entry != null && !d.applyTo(entry, widget.vault.file)) return true;
          final ok = await _saveVault();
          if (mounted) {
            setState(() {
              _selected = target;
              if (!_showingBin && _folder != null && !identical(_folder, d.folder)) _folder = d.folder;
            });
          }
          // A failed save keeps the change in memory (and in a kept copy), so
          // the editor can close either way.
          return ok || widget.vault.hasUnsavedChanges;
        },
      ),
    ));
    if (mounted) setState(() {});
  }

  Future<void> _delete(KdbxEntry entry) async {
    if (_savingNow) return;
    final title = titleOf(context, EntryView(entry));
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(Strings.of(context).moveToBinTitle(title)),
        content: Text(Strings.of(context).moveToBinBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(Strings.of(context).cancel)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(Strings.of(context).moveToBin)),
        ],
      ),
    );
    if (yes != true) return;
    widget.vault.file.deleteEntry(entry);
    setState(() => _selected = null);
    await _saveVault();
  }

  Future<void> _restoreFromBin(KdbxEntry entry) async {
    if (_savingNow) return;
    final folder = _folders.firstOrNull?.group ?? widget.vault.rootGroup;
    final choices = _folderChoices;
    final target = await showDialog<KdbxGroup>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(Strings.of(context).putBackWhere),
        children: [
          for (final f in choices)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, f.group),
              child: Text(f.label, style: TextStyle(fontWeight: identical(f.group, folder) ? FontWeight.w600 : null)),
            ),
        ],
      ),
    );
    if (target == null) return;
    widget.vault.file.move(entry, target);
    setState(() => _selected = null);
    await _saveVault();
  }

  Future<void> _newFolder() async {
    if (_savingNow) return;
    final parent = (_showingBin ? null : _folder) ?? widget.vault.rootGroup;
    final result = await showDialog<(String, KdbxGroup)>(
      context: context,
      builder: (_) => _FolderDialog(
        title: Strings.of(context).newFolder,
        action: Strings.of(context).createFolder,
        parent: parent,
        parents: _folderChoices,
        check: checkFolderName,
      ),
    );
    if (result == null || !mounted) return;
    final folder = createFolder(widget.vault.file, result.$2, result.$1);
    setState(() {
      _folder = folder;
      _showingBin = false;
      _selected = null;
    });
    await _saveVault();
  }

  Future<void> _renameFolder(KdbxGroup folder) async {
    if (_savingNow) return;
    final parent = folder.parent ?? widget.vault.rootGroup;
    final result = await showDialog<(String, KdbxGroup)>(
      context: context,
      builder: (_) => _FolderDialog(
        title: Strings.of(context).renameFolder,
        action: Strings.of(context).rename,
        initialName: folder.name.get() ?? '',
        parent: parent,
        check: (name, p) => checkFolderName(name, p, renaming: folder),
      ),
    );
    if (result == null || !mounted) return;
    if (!renameFolder(folder, result.$1)) return;
    setState(() {});
    await _saveVault();
  }

  Future<void> _openSettings() async {
    if (_savingNow) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SettingsScreen(
        settings: widget.settings,
        vault: widget.vault,
        repository: widget.repository,
        runSave: _saveVault,
      ),
    ));
    if (mounted) setState(() {});
  }

  void _pickFolder(KdbxGroup? g, {bool bin = false}) => setState(() {
        _folder = g;
        _showingBin = bin;
        _selected = null;
      });

  Future<void> _copy(String label, String value) async {
    await widget.clipboard.copy(value);
    if (!mounted) return;
    final secs = widget.clipboard.clearAfter.inSeconds;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(Strings.of(context).copied(label, secs)),
        duration: widget.clipboard.clearAfter,
        behavior: SnackBarBehavior.floating,
        width: 460,
        action: SnackBarAction(label: Strings.of(context).clearNow, onPressed: widget.clipboard.clearNow),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final entries = _visibleEntries;
    final selected = _selected == null ? null : EntryView(_selected!);
    final conflicts = _offeredConflicts;
    return Scaffold(
      body: Column(
        children: [
          _Header(
            name: widget.vault.name,
            status: _status,
            onSave: _saveVault,
            onSettings: _openSettings,
            onLock: widget.onLock,
          ),
          if (conflicts.isNotEmpty) _conflictBanner(conflicts),
          Expanded(
            // Nothing may change the vault while it is being written.
            child: AbsorbPointer(
              absorbing: _savingNow,
              child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 220, child: _folderPane()),
                const VerticalDivider(width: 1),
                SizedBox(width: 380, child: _entryPane(entries)),
                const VerticalDivider(width: 1),
                Expanded(
                  child: selected == null
                      ? Center(child: Text(Strings.of(context).selectEntryHint, style: const TextStyle(color: AppColors.muted)))
                      : _EntryDetails(
                          key: ObjectKey(_selected),
                          entry: selected,
                          inBin: _inBin(_selected!.parent),
                          onCopy: _copy,
                          onEdit: () => _openEditor(entry: _selected),
                          onDelete: () => _delete(_selected!),
                          onRestore: () => _restoreFromBin(_selected!),
                        ),
                ),
              ],
            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _folderPane() {
    Widget row(String label, int count, bool active, VoidCallback onTap,
        {int depth = 0, bool muted = false, Widget? trailing}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Material(
          color: active ? AppColors.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.fromLTRB(10.0 + depth * 14, 9, 10, 9),
              child: Row(children: [
                Expanded(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active ? AppColors.accentDark : (muted ? AppColors.muted : AppColors.text),
                      )),
                ),
                ?trailing,
                Text('$count', style: TextStyle(color: active ? AppColors.accentDark : AppColors.muted)),
              ]),
            ),
          ),
        ),
      );
    }

    final bin = _bin;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 0, 4),
          child: Row(children: [
            Expanded(
              child: Text(Strings.of(context).folders,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted, letterSpacing: 0.5)),
            ),
            IconButton(
              tooltip: Strings.of(context).newFolder,
              visualDensity: VisualDensity.compact,
              onPressed: _newFolder,
              icon: const Icon(Icons.create_new_folder_outlined, size: 18, color: AppColors.muted),
            ),
          ]),
        ),
        row(Strings.of(context).allEntries, _allEntries.length, _folder == null && !_showingBin, () => _pickFolder(null)),
        Expanded(
          child: ListView(children: [
            for (final f in _folders)
              row(f.group.name.get() ?? '', f.group.entries.length, identical(_folder, f.group) && !_showingBin,
                  () => _pickFolder(f.group),
                  depth: f.depth,
                  trailing: identical(_folder, f.group) && !_showingBin
                      ? Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _renameFolder(f.group),
                            child: Tooltip(
                              message: Strings.of(context).renameFolder,
                              child: const Padding(
                                padding: EdgeInsets.all(2),
                                child: Icon(Icons.edit_outlined, size: 15, color: AppColors.accentDark),
                              ),
                            ),
                          ),
                        )
                      : null),
          ]),
        ),
        if (bin != null)
          row(Strings.of(context).recycleBin, bin.getAllEntries().length, _showingBin, () => _pickFolder(null, bin: true), muted: true),
      ]),
    );
  }

  Widget _entryPane(List<EntryView> entries) {
    return ColoredBox(
      color: AppColors.surface,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: Strings.of(context).searchAllEntries,
                  prefixIcon: const Icon(Icons.search, size: 18),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: _savingNow ? null : () => _openEditor(),
              child: Text(Strings.of(context).newEntryButton),
            ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Text(_query.isEmpty ? Strings.of(context).noEntriesHere : Strings.of(context).nothingMatches(_query),
                      style: const TextStyle(color: AppColors.muted)))
              : ListView.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, color: AppColors.tile),
                  itemBuilder: (context, i) {
                    final e = entries[i];
                    final active = identical(e.entry, _selected);
                    return Material(
                      color: active ? AppColors.accentSoft : AppColors.surface,
                      child: InkWell(
                        onTap: () => setState(() => _selected = e.entry),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(children: [
                            _Initial(titleOf(context, e)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(titleOf(context, e), overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                                if (e.userName.isNotEmpty)
                                  Text(e.userName,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                              ]),
                            ),
                            Text(e.modified == null ? '' : Strings.of(context).shortAge(DateTime.now().toUtc().difference(e.modified!.toUtc())), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.status,
    required this.onSave,
    required this.onSettings,
    required this.onLock,
  });
  final String name;
  final SaveStatus status;
  final Future<bool> Function() onSave;
  final VoidCallback onSettings;
  final VoidCallback onLock;

  Widget _status(BuildContext context) => switch (status) {
        SaveStatus.saved => Row(children: [
            const Icon(Icons.check, size: 16, color: AppColors.ok),
            const SizedBox(width: 6),
            Text(Strings.of(context).savedStatus, style: const TextStyle(color: AppColors.ok, fontSize: 13)),
          ]),
        SaveStatus.saving => Row(children: [
            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 8),
            Text(Strings.of(context).saving, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ]),
        SaveStatus.unsaved => Row(children: [
            Text(Strings.of(context).notSavedYet, style: const TextStyle(color: Color(0xFFB54708), fontSize: 13, fontWeight: FontWeight.w500)),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: onSave, child: Text(Strings.of(context).trySavingAgain)),
          ]),
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(children: [
        const AppMark(size: 16),
        const SizedBox(width: 10),
        Text(Strings.of(context).appName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(width: 16),
        Text('$name.kdbx', style: const TextStyle(color: AppColors.muted)),
        const SizedBox(width: 16),
        _status(context),
        const Spacer(),
        IconButton(
          tooltip: Strings.of(context).settings,
          onPressed: onSettings,
          icon: const Icon(Icons.settings_outlined, size: 20),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.text, minimumSize: const Size(0, 36)),
          onPressed: onLock,
          icon: const Icon(Icons.lock_outline, size: 16),
          label: Text(Strings.of(context).lock),
        ),
      ]),
    );
  }
}

class _Initial extends StatelessWidget {
  const _Initial(this.title, {this.size = 36});
  final String title;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = title.isEmpty ? '?' : title.characters.first.toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: AppColors.tile, borderRadius: BorderRadius.circular(8)),
      child: Text(letter, style: TextStyle(fontWeight: FontWeight.w700, fontSize: size * 0.42)),
    );
  }
}

class _EntryDetails extends StatefulWidget {
  const _EntryDetails({
    super.key,
    required this.entry,
    required this.inBin,
    required this.onCopy,
    required this.onEdit,
    required this.onDelete,
    required this.onRestore,
  });
  final EntryView entry;
  final bool inBin;
  final Future<void> Function(String label, String value) onCopy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onRestore;

  @override
  State<_EntryDetails> createState() => _EntryDetailsState();
}

class _EntryDetailsState extends State<_EntryDetails> {
  final _revealed = <String>{};

  Widget _field(String label, String value, {bool hidden = false, bool copy = true}) {
    final shown = !hidden || _revealed.contains(label);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 2),
            SelectableText(
              shown ? value : '•' * 12,
              style: TextStyle(letterSpacing: shown ? null : 2, fontFamily: hidden && shown ? 'Consolas' : null),
            ),
          ]),
        ),
        if (hidden)
          IconButton(
            tooltip: shown ? Strings.of(context).hide : Strings.of(context).show,
            icon: Icon(shown ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
            onPressed: () => setState(() => shown ? _revealed.remove(label) : _revealed.add(label)),
          ),
        if (copy) ...[
          const SizedBox(width: 6),
          OutlinedButton(onPressed: () => widget.onCopy(label, value), child: Text(Strings.of(context).copy)),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    return ListView(padding: const EdgeInsets.fromLTRB(28, 24, 28, 80), children: [
      Row(children: [
        _Initial(titleOf(context, e), size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titleOf(context, e), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            Text(
              [if (e.folderName.isNotEmpty) e.folderName, if (e.modified != null) Strings.of(context).changedAgo(DateTime.now().toUtc().difference(e.modified!.toUtc()))]
                  .join(' · '),
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ]),
        ),
        if (widget.inBin)
          OutlinedButton(onPressed: widget.onRestore, child: Text(Strings.of(context).putBack))
        else ...[
          IconButton(
            tooltip: Strings.of(context).moveToBin,
            icon: const Icon(Icons.delete_outline, size: 20),
            onPressed: widget.onDelete,
          ),
          const SizedBox(width: 4),
          OutlinedButton(onPressed: widget.onEdit, child: Text(Strings.of(context).edit)),
        ],
      ]),
      const SizedBox(height: 18),
      if (e.userName.isNotEmpty) _field(Strings.of(context).userName, e.userName),
      if (e.password.isNotEmpty) _field(Strings.of(context).password, e.password, hidden: true),
      if (e.url.isNotEmpty) _field(Strings.of(context).website, e.url),
      if (e.notes.isNotEmpty) _field(Strings.of(context).notes, e.notes, copy: false),
      for (final f in e.customFields) _field(f.name, f.value, hidden: f.hidden),
      const SizedBox(height: 6),
      Text(
        e.historyCount == 0
            ? Strings.of(context).noEarlierVersions
            : Strings.of(context).historyCount(e.historyCount),
        style: const TextStyle(color: AppColors.muted, fontSize: 13),
      ),
    ]);
  }
}

/// Asks for a folder name and, for a new folder, where to put it.
/// Returns the name and the parent folder.
class _FolderDialog extends StatefulWidget {
  const _FolderDialog({
    required this.title,
    required this.action,
    required this.parent,
    required this.check,
    this.parents,
    this.initialName = '',
  });

  final String title;
  final String action;
  final KdbxGroup parent;
  final FolderNameProblem? Function(String name, KdbxGroup parent) check;

  /// Where the folder can go; null when that can't be changed (renaming).
  final List<FolderChoice>? parents;
  final String initialName;

  @override
  State<_FolderDialog> createState() => _FolderDialogState();
}

class _FolderDialogState extends State<_FolderDialog> {
  late final _name = TextEditingController(text: widget.initialName)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initialName.length);
  late KdbxGroup _parent = widget.parent;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final problem = widget.check(_name.text, _parent);
    if (problem != null) {
      setState(() => _error = Strings.of(context).folderProblem(problem, _name.text.trim()));
      return;
    }
    Navigator.of(context).pop((_name.text.trim(), _parent));
  }

  @override
  Widget build(BuildContext context) {
    final parents = widget.parents;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(Strings.of(context).name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          TextField(
            controller: _name,
            autofocus: true,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
          ),
          if (parents != null) ...[
            const SizedBox(height: 14),
            Text(Strings.of(context).inside, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            DropdownButton<KdbxGroup>(
              isExpanded: true,
              value: _parent,
              onChanged: (g) => setState(() {
                if (g != null) _parent = g;
                _error = null;
              }),
              items: [for (final f in parents) DropdownMenuItem(value: f.group, child: Text(f.label))],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Color(0xFFB42318))),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(Strings.of(context).cancel)),
        FilledButton(onPressed: _name.text.trim().isEmpty ? null : _submit, child: Text(widget.action)),
      ],
    );
  }
}

/// An entry's title, or "(no title)" in the app's language.
String titleOf(BuildContext context, EntryView e) => e.title.isEmpty ? Strings.of(context).noTitle : e.title;
