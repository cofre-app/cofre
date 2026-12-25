import 'package:material_ui/material_ui.dart';

import '../app/app_settings.dart';
import '../app/password_tools.dart';
import '../app/theme.dart';
import '../vault/vault_repository.dart';
import '../l10n/strings.dart';
import 'generator_dialog.dart';

/// Runs a save started from settings and reports how it went (status in the
/// header, "Saved." or an error dialog). Returns true when it worked.
typedef RunSave = Future<bool> Function(Future<SaveResult> Function() save);

/// App settings (this computer) and settings of the open vault.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.vault,
    required this.repository,
    required this.runSave,
  });

  final AppSettings settings;
  final OpenedVault vault;
  final VaultRepository repository;
  final RunSave runSave;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const historyChoices = [0, 3, 5, 10, 20, 30, 50, -1];

  bool _busy = false;

  Future<void> _setHistoryLimit(int limit) async {
    setState(() => _busy = true);
    await widget.runSave(() => widget.repository.setHistoryLimit(widget.vault, limit));
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _changePassword() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ChangePasswordDialog(
        isCurrent: (pw) => widget.repository.isMasterPassword(widget.vault, pw),
        change: (pw) => widget.runSave(() => widget.repository.changeMasterPassword(widget.vault, pw)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(children: [
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(children: [
            TextButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: Text(Strings.of(context).backToEntries),
            ),
            const SizedBox(width: 8),
            Text(Strings.of(context).settings, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          ]),
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: widget.settings,
            builder: (context, _) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _securityCard(),
                    const SizedBox(height: 20),
                    _vaultCard(),
                    const SizedBox(height: 20),
                    _browserCard(),
                    const SizedBox(height: 20),
                    _languageCard(),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _securityCard() {
    final s = widget.settings;
    final t = Strings.of(context);
    return _Card(
      title: t.security,
      note: t.securityNote,
      children: [
        _Row(
          label: t.clearClipboardAfter,
          control: _Choice<int>(
            key: const ValueKey('clipboardSeconds'),
            value: s.clipboardSeconds,
            choices: AppSettings.clipboardChoices,
            label: t.seconds,
            onChanged: s.setClipboardSeconds,
          ),
        ),
        _Row(
          label: t.lockAfterIdle,
          control: _Choice<int>(
            key: const ValueKey('autoLockMinutes'),
            value: s.autoLockMinutes,
            choices: AppSettings.autoLockChoices,
            label: t.minutes,
            onChanged: s.setAutoLockMinutes,
          ),
        ),
        _Row(
          label: t.lockWithWindows,
          control: Align(
            alignment: Alignment.centerLeft,
            child: Switch(
              key: const ValueKey('lockWithWindows'),
              value: s.lockWithWindows,
              onChanged: s.setLockWithWindows,
            ),
          ),
        ),
      ],
    );
  }

  Widget _vaultCard() {
    final limit = widget.vault.historyLimit;
    // A file without a limit, or with any negative one, keeps everything.
    final current = (limit == null || limit < 0) ? -1 : limit;
    final t = Strings.of(context);
    return _Card(
      title: t.thisVault,
      note: t.thisVaultNote,
      children: [
        _Row(
          label: t.file,
          control: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SelectableText(widget.vault.path, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 4),
            Text(t.mergeNote,
                style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
        ),
        _Row(
          label: t.masterPassword,
          control: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(onPressed: _busy ? null : _changePassword, child: Text(t.changeMasterPassword)),
          ),
        ),
        _Row(
          label: t.keepVersions,
          control: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Choice<int>(
              key: const ValueKey('historyLimit'),
              value: current,
              choices: historyChoices,
              label: t.versions,
              onChanged: _busy ? null : _setHistoryLimit,
            ),
            const SizedBox(height: 4),
            Text(t.lowerLimitNote,
                style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
        ),
      ],
    );
  }
}

extension on _SettingsScreenState {
  Widget _browserCard() {
    final t = Strings.of(context);
    final browsers = widget.settings.browsers;
    return _Card(
      title: t.browsers,
      note: t.browsersNote,
      children: [
        if (browsers.isEmpty) Text(t.noBrowsers, style: const TextStyle(color: AppColors.muted)),
        for (final b in browsers)
          _Row(
            label: b.name,
            control: Row(children: [
              Expanded(child: Text(t.allowedOn(t.date(b.since)), style: const TextStyle(color: AppColors.muted))),
              OutlinedButton(
                key: ValueKey('removeBrowser-${b.id}'),
                onPressed: () => widget.settings.removeBrowser(b.id),
                child: Text(t.remove),
              ),
            ]),
          ),
      ],
    );
  }

  Widget _languageCard() {
    final s = widget.settings;
    final t = Strings.of(context);
    return _Card(
      title: t.language,
      note: t.languageNote,
      children: [
        _Row(
          label: t.language,
          control: _Choice<String>(
            key: const ValueKey('language'),
            value: s.languageCode ?? '',
            choices: const ['', 'en', 'es'],
            // Each language is named in itself, so it can be found in either.
            label: (code) => switch (code) { 'en' => 'English', 'es' => 'Español', _ => t.sameAsWindows },
            onChanged: (code) => s.setLanguageCode(code.isEmpty ? null : code),
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.children, this.note});
  final String title;
  final String? note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        if (note != null) ...[
          const SizedBox(height: 4),
          Text(note!, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
        ],
        for (final c in children) ...[const SizedBox(height: 18), c],
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.control});
  final String label;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        width: 230,
        child: Padding(
          padding: const EdgeInsets.only(top: 8, right: 12),
          child: Text(label, style: const TextStyle(fontSize: 14)),
        ),
      ),
      Expanded(child: control),
    ]);
  }
}

class _Choice<T> extends StatelessWidget {
  const _Choice({super.key, required this.value, required this.choices, required this.label, required this.onChanged});
  final T value;
  final List<T> choices;
  final String Function(T) label;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    // Keep a value set elsewhere (by KeePass, say) even if it isn't one of ours.
    final all = choices.contains(value) ? choices : [value, ...choices];
    return Align(
      alignment: Alignment.centerLeft,
      child: DropdownButton<T>(
        value: value,
        onChanged: onChanged == null ? null : (v) => v == null || v == value ? null : onChanged!(v),
        items: [for (final c in all) DropdownMenuItem(value: c, child: Text(label(c)))],
      ),
    );
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog({required this.isCurrent, required this.change});
  final bool Function(String password) isCurrent;
  final Future<bool> Function(String password) change;

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  bool _show = false;
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    // Don't leave the passwords sitting in the controllers.
    for (final c in [_current, _next, _again]) {
      c.clear();
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready => _current.text.isNotEmpty && _next.text.isNotEmpty && _again.text.isNotEmpty && !_working;

  Future<void> _submit() async {
    if (!_ready) return;
    if (!widget.isCurrent(_current.text)) {
      setState(() => _error = Strings.of(context).notCurrentPassword);
      _current.clear();
      return;
    }
    if (_next.text != _again.text) {
      setState(() => _error = Strings.of(context).passwordsDontMatch);
      return;
    }
    if (_next.text == _current.text) {
      setState(() => _error = Strings.of(context).sameAsCurrent);
      return;
    }
    setState(() {
      _error = null;
      _working = true;
    });
    final messenger = ScaffoldMessenger.of(context);
    final done = Strings.of(context).passwordChanged;
    final saved = await widget.change(_next.text);
    // Not on top any more: the vault was locked meanwhile, which closed this.
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    Navigator.of(context).pop();
    if (saved) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 460,
          content: Text(done),
        ));
    }
  }

  Widget _field(String label, TextEditingController c, {bool autofocus = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          TextField(
            controller: c,
            autofocus: autofocus,
            obscureText: !_show,
            enableSuggestions: false,
            autocorrect: false,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final strength = Strength.fromBits(estimateBits(_next.text));
    return AlertDialog(
      title: Text(Strings.of(context).changeMasterPasswordTitle),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _field(Strings.of(context).currentMasterPassword, _current, autofocus: true),
          _field(Strings.of(context).newMasterPassword, _next),
          if (_next.text.isNotEmpty) ...[
            StrengthBar(strength: strength),
            const SizedBox(height: 14),
          ],
          _field(Strings.of(context).newMasterPasswordAgain, _again),
          Row(children: [
            Checkbox(value: _show, onChanged: (v) => setState(() => _show = v ?? false)),
            Text(Strings.of(context).showPasswords),
          ]),
          const SizedBox(height: 6),
          Text(
            Strings.of(context).changePasswordNote,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Color(0xFFB42318))),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.of(context).pop(), child: Text(Strings.of(context).cancel)),
        FilledButton(
          onPressed: _ready ? _submit : null,
          child: _working
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(Strings.of(context).changePassword),
        ),
      ],
    );
  }
}
