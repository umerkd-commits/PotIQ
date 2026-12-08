import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';

/// Shared sign and color treatment for every Points Mode balance surface.
class PointsBalanceText extends StatelessWidget {
  const PointsBalanceText({
    super.key,
    required this.value,
    this.label,
    this.style,
    this.currencyCode,
    this.minorUnits = false,
  });

  final int value;
  final String? label;
  final TextStyle? style;
  final String? currencyCode;
  final bool minorUnits;

  static const positiveColor = Color(0xFF4ADE80);
  static const negativeColor = Color(0xFFF87171);
  static const neutralColor = PotiqColors.textDisabled;

  String get formattedValue {
    final amount = minorUnits
        ? (value.abs() / 100).toStringAsFixed(2)
        : value.abs().toString();
    final sign = value > 0
        ? '+'
        : value < 0
        ? '−'
        : '';
    final currency = currencyCode == null ? '' : '$currencyCode ';
    return '$sign$currency$amount';
  }

  @override
  Widget build(BuildContext context) {
    final color = value > 0
        ? positiveColor
        : value < 0
        ? negativeColor
        : neutralColor;
    final text = label == null ? formattedValue : '$label  $formattedValue';
    return Text(
      text,
      style: (style ?? Theme.of(context).textTheme.bodyMedium)?.copyWith(
        color: color,
      ),
    );
  }
}
