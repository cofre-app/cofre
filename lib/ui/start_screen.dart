import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../app/theme.dart';
import 'widgets.dart';

/// First screen when no vault has been chosen yet.
class StartScreen extends StatelessWidget {
  const StartScreen({super.key, required this.onVaultChosen, required this.onCreateNew});

  final ValueChanged<String> onVaultChosen;
  final VoidCallback onCreateNew;

  Future<void> _pick(String label) async {
    final group = XTypeGroup(label: label, extensions: const ['kdbx']);
    final file = await openFile(acceptedTypeGroups: [group]);
    if (file != null) onVaultChosen(file.path);
  }

  @override
  Widget build(BuildContext context) {
    return CenteredCard(
      children: [
        const AppMark(),
        const SizedBox(height: 20),
        Text(Strings.of(context).openYourVault, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(
          Strings.of(context).openVaultHint,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, height: 1.4),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => _pick(Strings.of(context).keepassVault),
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: Text(Strings.of(context).openVaultFile),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: onCreateNew,
            icon: const Icon(Icons.add, size: 18),
            label: Text(Strings.of(context).createNewVault),
          ),
        ),
      ],
    );
  }
}
