import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';

/// Compact, single-line elapsed-time display shared by snooker formats.
/// The text scales down in the circle rather than wrapping at phone widths or
/// when a match lasts longer than an hour.
class ShotTimerDisplay extends StatelessWidget {
  const ShotTimerDisplay({super.key, required this.elapsed, this.size = 66});

  final Duration elapsed;
  final double size;

  String get formattedTime {
    final seconds = elapsed.inSeconds.clamp(0, 999999999);
    final minutes = seconds ~/ 60;
    final remainder = (seconds % 60).toString().padLeft(2, '0');
    return '${minutes.toString().padLeft(2, '0')}:$remainder';
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Shot timer, $formattedTime elapsed',
    child: SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: PotiqColors.emeraldTint,
          border: Border.all(color: PotiqColors.emerald, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formattedTime,
                maxLines: 1,
                softWrap: false,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: PotiqColors.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
