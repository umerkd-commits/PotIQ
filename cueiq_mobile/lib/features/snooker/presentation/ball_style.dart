import 'package:material_ui/material_ui.dart';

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
              child: Center(
                child: Text(
                  '+${ball.points}',
                  style: TextStyle(color: ballInk(ball), fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
