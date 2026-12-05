import 'package:material_ui/material_ui.dart';

/// The supplied PotIQ eye mark and a typeset wordmark for in-app branding.
class PotiqLogo extends StatelessWidget {
  const PotiqLogo({super.key, this.size = 56, this.showWordmark = false});

  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final eye = ClipRRect(
      borderRadius: BorderRadius.circular(size),
      child: Image.asset(
        'assets/brand/potiq_eye_logo.jpg',
        width: size,
        height: size,
        fit: BoxFit.cover,
        semanticLabel: 'PotIQ eye logo',
      ),
    );
    if (!showWordmark) return eye;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        eye,
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Pot',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1.4,
                ),
              ),
              TextSpan(
                text: 'IQ',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: const Color(0xFF10B981),
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
