import 'package:material_ui/material_ui.dart';

import '../theme/potiq_colors.dart';

/// Subtle shared emerald tint behind PotIQ's dark content surfaces.
class PotiqPageBackground extends StatelessWidget {
  const PotiqPageBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-1, -1),
          radius: 1.35,
          colors: [PotiqColors.emeraldTint, PotiqColors.canvas],
        ),
      ),
      child: child,
    );
  }
}
