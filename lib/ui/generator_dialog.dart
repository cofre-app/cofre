import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../app/password_tools.dart';
import '../app/theme.dart';

/// Shows the password generator. Returns the chosen password, or null.
Future<String?> showGeneratorDialog(BuildContext context, {Future<void> Function(String)? onCopy}) {
  return showDialog<String>(context: context, builder: (_) => _GeneratorDialog(onCopy: onCopy));
}

class _GeneratorDialog extends StatefulWidget {
  const _GeneratorDialog({this.onCopy});
  final Future<void> Function(String)? onCopy;

  @override
  State<_GeneratorDialog> createState() => _GeneratorDialogState();
}

class _GeneratorDialogState extends State<_GeneratorDialog> {
  var _options = const GeneratorOptions();
  late String _password = generatePassword(_options);

  void _update(GeneratorOptions o) {
    if (!o.isValid) return; // keep at least one kind ticked
    setState(() {
      _options = o;
      _password = generatePassword(o);
    });
  }

  @override
  Widget build(BuildContext context) {
    final strength = Strength.fromBits(_options.bits);
    Widget check(String label, bool value, GeneratorOptions Function(bool) change) => CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(label),
          value: value,
          onChanged: (v) => _update(change(v ?? false)),
        );

    return AlertDialog(
      title: Text(Strings.of(context).generateTitle),
      content: SizedBox(
        width: 520,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            decoration: BoxDecoration(
              color: AppColors.ground,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(children: [
              Expanded(
                child: SelectableText(_password, style: const TextStyle(fontFamily: 'Consolas', fontSize: 20, letterSpacing: 0.5)),
              ),
              IconButton(
                tooltip: Strings.of(context).newPasswordTooltip,
                icon: const Icon(Icons.refresh),
                onPressed: () => setState(() => _password = generatePassword(_options)),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          StrengthBar(strength: strength, detail: Strings.of(context).aboutBits(_options.bits.round())),
          const SizedBox(height: 16),
          Row(children: [
            Text(Strings.of(context).length, style: const TextStyle(fontWeight: FontWeight.w500)),
            Expanded(
              child: Slider(
                min: 8,
                max: 64,
                divisions: 56,
                value: _options.length.toDouble(),
                label: '${_options.length}',
                onChanged: (v) => _update(_options.copyWith(length: v.round())),
              ),
            ),
            SizedBox(width: 28, child: Text('${_options.length}', textAlign: TextAlign.right)),
          ]),
          Row(children: [
            Expanded(child: check(Strings.of(context).upperCase, _options.upper, (v) => _options.copyWith(upper: v))),
            Expanded(child: check(Strings.of(context).lowerCase, _options.lower, (v) => _options.copyWith(lower: v))),
          ]),
          Row(children: [
            Expanded(child: check(Strings.of(context).digits, _options.digits, (v) => _options.copyWith(digits: v))),
            Expanded(child: check(Strings.of(context).symbols, _options.symbols, (v) => _options.copyWith(symbols: v))),
          ]),
          check(Strings.of(context).avoidLookAlikes, _options.avoidLookAlikes,
              (v) => _options.copyWith(avoidLookAlikes: v)),
        ]),
      ),
      actions: [
        if (widget.onCopy != null)
          OutlinedButton(onPressed: () => widget.onCopy!(_password), child: Text(Strings.of(context).copy)),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(Strings.of(context).cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, _password), child: Text(Strings.of(context).usePassword)),
      ],
    );
  }
}

/// Four-segment strength meter with a label.
class StrengthBar extends StatelessWidget {
  const StrengthBar({super.key, required this.strength, this.detail});
  final Strength strength;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final color = switch (strength) {
      Strength.weak => const Color(0xFFB42318),
      Strength.fair => const Color(0xFFB54708),
      _ => AppColors.ok,
    };
    return Row(children: [
      for (var i = 0; i < 4; i++)
        Container(
          width: 46,
          height: 6,
          margin: const EdgeInsets.only(right: 4),
          decoration: BoxDecoration(
            color: i < strength.bars ? color : AppColors.tile,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      const SizedBox(width: 8),
      if (strength != Strength.empty)
        Flexible(
          child: Text(
            [Strings.of(context).strength(strength), ?detail].join(' · '),
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
    ]);
  }
}
