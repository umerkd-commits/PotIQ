import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../domain/snooker_ball.dart';

Color ballColor(SnookerBall ball) {
  return switch (ball) {
    SnookerBall.red => const Color(0xFFD32A24),
    SnookerBall.yellow => const Color(0xFFF2D338),
    SnookerBall.green => const Color(0xFF1F8A43),
    SnookerBall.brown => const Color(0xFF8A5A32),
    SnookerBall.blue => const Color(0xFF2E62D6),
    SnookerBall.pink => const Color(0xFFE58AAA),
    SnookerBall.black => const Color(0xFF161616),
  };
}

Color ballInk(SnookerBall ball) {
  return switch (ball) {
    SnookerBall.yellow || SnookerBall.pink => const Color(0xFF1A1A1A),
    _ => const Color(0xFFF7F7F7),
  };
}

class BallButton extends StatelessWidget {
  const BallButton({
    super.key,
    required this.ball,
    required this.onPressed,
    this.enabled = true,
  });

  final SnookerBall ball;
  final VoidCallback? onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = ballColor(ball);
    return Semantics(
      button: true,
      label: '${ball.label} plus ${ball.points}',
      child: Opacity(
        opacity: enabled ? 1 : 0.35,
        child: Material(
          color: color,
          shape: const CircleBorder(),
          elevation: enabled ? 2 : 0,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: enabled ? onPressed : null,
            child: SizedBox(
              width: 52,
              height: 52,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SnookerBallVisual(color: color, diameter: 52),
                  Text(
                    '+${ball.points}',
                    style: TextStyle(
                      color: ballInk(ball),
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      shadows: [
                        Shadow(
                          color: Colors.black.withValues(alpha: .35),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A shaded, reflective ball surface shared by the snooker scoring modes.
class SnookerBallVisual extends StatelessWidget {
  const SnookerBallVisual({super.key, required this.color, this.diameter = 48});

  final Color color;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final highlight = Color.lerp(color, Colors.white, .66)!;
    final midtone = Color.lerp(color, Colors.white, .09)!;
    final shade = Color.lerp(color, Colors.black, .52)!;
    return SizedBox.square(
      dimension: diameter,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-.34, -.42),
            radius: .88,
            colors: [highlight, midtone, color, shade],
            stops: const [0, .17, .62, 1],
          ),
          border: Border.all(
            color: Color.lerp(color, Colors.white, .2)!,
            width: .6,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .5),
              blurRadius: diameter * .15,
              offset: Offset(0, diameter * .08),
            ),
            BoxShadow(
              color: color.withValues(alpha: .2),
              blurRadius: diameter * .12,
              spreadRadius: -diameter * .12,
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              left: diameter * .22,
              top: diameter * .13,
              child: Container(
                width: diameter * .2,
                height: diameter * .1,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(diameter),
                  gradient: LinearGradient(
                    colors: [
                      Colors.white.withValues(alpha: .62),
                      Colors.white.withValues(alpha: .02),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              right: diameter * .2,
              bottom: diameter * .18,
              child: Container(
                width: diameter * .12,
                height: diameter * .06,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(diameter),
                  color: Colors.white.withValues(alpha: .1),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A labelled and tappable scoring control with a physical-ball visual.
class SnookerBallScoringControl extends StatelessWidget {
  const SnookerBallScoringControl({
    super.key,
    required this.name,
    required this.points,
    required this.color,
    required this.onPressed,
    this.enabled = true,
    this.ballDiameter = 46,
  });

  final String name;
  final int points;
  final Color color;
  final VoidCallback? onPressed;
  final bool enabled;
  final double ballDiameter;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$name, $points points',
    child: Opacity(
      opacity: enabled ? 1 : .38,
      child: Material(
        color: PotiqColors.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onPressed : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 110),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: PotiqColors.borderSubtle),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SnookerBallVisual(color: color, diameter: ballDiameter),
                const SizedBox(height: 7),
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  '+$points',
                  style: const TextStyle(
                    color: PotiqColors.emerald,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
