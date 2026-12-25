import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

/// The app's icon, for the start and unlock screens.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/app_icon.png', // drawn by tools/make_icon.ps1
      width: size * 1.4,
      height: size * 1.4,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }
}

/// A white card in the middle of the window, for the start and unlock screens.
class CenteredCard extends StatelessWidget {
  const CenteredCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: 420,
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    );
  }
}
