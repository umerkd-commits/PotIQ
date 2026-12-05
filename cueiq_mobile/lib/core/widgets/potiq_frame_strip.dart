import 'package:material_ui/material_ui.dart';

import '../theme/potiq_colors.dart';

class PotiqFrameScore {
  const PotiqFrameScore({required this.frameNumber, required this.score});

  final int frameNumber;
  final String score;
}

/// Shared compact frame history strip for singles and doubles scoreboards.
class PotiqFrameStrip extends StatelessWidget {
  const PotiqFrameStrip({
    super.key,
    required this.frameCount,
    required this.currentFrame,
    required this.currentScore,
    required this.completedFrames,
  });

  final int frameCount;
  final int currentFrame;
  final String currentScore;
  final List<PotiqFrameScore> completedFrames;

  @override
  Widget build(BuildContext context) {
    final completedByNumber = {
      for (final frame in completedFrames) frame.frameNumber: frame.score,
    };
    return SizedBox(
      height: 49,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: frameCount,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final number = index + 1;
          final isCurrent = number == currentFrame;
          final score = isCurrent
              ? currentScore
              : completedByNumber[number] ?? '–';
          return Container(
            width: 62,
            decoration: BoxDecoration(
              color: isCurrent ? PotiqColors.emeraldSoft : PotiqColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isCurrent
                    ? PotiqColors.emerald
                    : PotiqColors.borderSubtle,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'F$number',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: isCurrent
                        ? PotiqColors.emerald
                        : PotiqColors.textSecondary,
                  ),
                ),
                Text(score, style: Theme.of(context).textTheme.labelMedium),
              ],
            ),
          );
        },
      ),
    );
  }
}
