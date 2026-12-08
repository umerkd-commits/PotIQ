import 'package:material_ui/material_ui.dart';

import '../domain/century_game.dart';

Color centuryBallColor(CenturyBall ball) => switch (ball) {
  CenturyBall.red => const Color(0xFFD32A24),
  CenturyBall.yellow => const Color(0xFFF2D338),
  CenturyBall.green => const Color(0xFF1F8A43),
  CenturyBall.brown => const Color(0xFF8A5A32),
  CenturyBall.blue => const Color(0xFF2E62D6),
  CenturyBall.pink => const Color(0xFFE58AAA),
  CenturyBall.black => const Color(0xFF161616),
};
