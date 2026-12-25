import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../l10n/strings.dart';
import '../app/theme.dart';
import '../vault/vault_repository.dart';
import 'widgets.dart';

/// Asks for the master password of a known vault file.
class UnlockScreen extends StatefulWidget {
  const UnlockScreen({
    super.key,
    required this.vaultPath,
    required this.repository,
    required this.onUnlocked,
    required this.onChooseOther,
  });

  final String vaultPath;
  final VaultRepository repository;
  final ValueChanged<OpenedVault> onUnlocked;
  final VoidCallback onChooseOther;

  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  final _password = TextEditingController();
  final _focus = FocusNode();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.clear();
    _password.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_busy || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    // Let the spinner paint before the (CPU-heavy) key derivation starts.
    await Future<void>.delayed(const Duration(milliseconds: 16));
    try {
      final vault = await widget.repository.open(widget.vaultPath, _password.text);
      _password.clear();
      if (mounted) widget.onUnlocked(vault);
    } on OpenVaultException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = Strings.of(context).openError(e.error);
        if (e.error == OpenVaultError.wrongPassword) _password.clear();
      });
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = p.basenameWithoutExtension(widget.vaultPath);
    return CenteredCard(
      children: [
        const AppMark(),
        const SizedBox(height: 20),
        Text(name, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
          widget.vaultPath,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _password,
          focusNode: _focus,
          autofocus: true,
          obscureText: _obscure,
          enabled: !_busy,
          enableSuggestions: false,
          autocorrect: false,
          onSubmitted: (_) => _unlock(),
          // Rebuild so the Unlock button enables, and clear any old error.
          onChanged: (_) => setState(() => _error = null),
          decoration: InputDecoration(
            labelText: Strings.of(context).masterPassword,
            errorText: _error,
            errorMaxLines: 2,
            suffixIcon: IconButton(
              tooltip: _obscure ? Strings.of(context).showPassword : Strings.of(context).hidePassword,
              icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _busy || _password.text.isEmpty ? null : _unlock,
            child: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(Strings.of(context).unlock),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : widget.onChooseOther,
          child: Text(Strings.of(context).openDifferentVault),
        ),
      ],
    );
  }
}
