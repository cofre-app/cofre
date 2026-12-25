import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../app/password_tools.dart';
import '../app/theme.dart';
import '../vault/vault_repository.dart';
import '../l10n/strings.dart';
import 'generator_dialog.dart';
import 'widgets.dart';

/// Makes a new, empty vault: where to save it and its master password.
class CreateVaultScreen extends StatefulWidget {
  const CreateVaultScreen({
    super.key,
    required this.repository,
    required this.onCreated,
    required this.onBack,
    this.chooseLocation,
  });

  final VaultRepository repository;
  final ValueChanged<OpenedVault> onCreated;
  final VoidCallback onBack;

  /// Asks where to save. Defaults to the Windows save dialog; tests replace it.
  final Future<String?> Function()? chooseLocation;

  @override
  State<CreateVaultScreen> createState() => _CreateVaultScreenState();
}

class _CreateVaultScreenState extends State<CreateVaultScreen> {
  final _password = TextEditingController();
  final _again = TextEditingController();
  String? _path;
  bool _show = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_password, _again]) {
      c.clear();
      c.dispose();
    }
    super.dispose();
  }

  Future<String?> _saveDialog() async {
    final s = Strings.of(context);
    final group = XTypeGroup(label: s.keepassVault, extensions: const ['kdbx']);
    final location = await getSaveLocation(
      acceptedTypeGroups: [group],
      suggestedName: s.suggestedFileName,
      confirmButtonText: s.saveDialogButton,
    );
    return location?.path;
  }

  Future<void> _choose() async {
    var path = await (widget.chooseLocation ?? _saveDialog)();
    if (path == null) return;
    if (p.extension(path).toLowerCase() != '.kdbx') path = '$path.kdbx';
    setState(() {
      _path = path;
      _error = null;
    });
  }

  bool get _ready => _path != null && _password.text.isNotEmpty && _again.text.isNotEmpty && !_busy;

  Future<void> _create() async {
    if (!_ready) return;
    if (_password.text != _again.text) {
      setState(() => _error = Strings.of(context).passwordsDontMatch);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    // Let the spinner show before the key derivation keeps the app busy.
    await Future<void>.delayed(const Duration(milliseconds: 16));
    try {
      final vault = await widget.repository.create(_path!, _password.text);
      if (!mounted) return;
      widget.onCreated(vault);
    } on CreateVaultException catch (e) {
      if (mounted) setState(() => _error = Strings.of(context).createError(e.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String label, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          TextField(
            controller: c,
            obscureText: !_show,
            enableSuggestions: false,
            autocorrect: false,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _create(),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final strength = Strength.fromBits(estimateBits(_password.text));
    return CenteredCard(
      children: [
        const AppMark(),
        const SizedBox(height: 20),
        Text(Strings.of(context).createVaultTitle,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(
          Strings.of(context).createVaultHint,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, height: 1.4),
        ),
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Strings.of(context).vaultFile, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            if (_path != null) ...[
              Text(_path!, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 6),
            ],
            OutlinedButton.icon(
              onPressed: _busy ? null : _choose,
              icon: const Icon(Icons.save_outlined, size: 16),
              label: Text(_path == null ? Strings.of(context).chooseWhereToSave : Strings.of(context).changeLocation),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        _field(Strings.of(context).masterPassword, _password),
        if (_password.text.isNotEmpty) ...[
          StrengthBar(strength: strength),
          const SizedBox(height: 14),
        ],
        _field(Strings.of(context).masterPasswordAgain, _again),
        Row(children: [
          Checkbox(value: _show, onChanged: (v) => setState(() => _show = v ?? false)),
          Text(Strings.of(context).showPasswords),
        ]),
        const SizedBox(height: 6),
        Text(
          Strings.of(context).forgetWarning,
          style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: Color(0xFFB42318))),
        ],
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _ready ? _create : null,
            child: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(Strings.of(context).createVault),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: _busy ? null : widget.onBack, child: Text(Strings.of(context).back)),
      ],
    );
  }
}
