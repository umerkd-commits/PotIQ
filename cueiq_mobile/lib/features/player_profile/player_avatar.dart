import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

enum CueAvatarFamily { ball, cue, geometry, emblem }

class CueAvatarDefinition {
  const CueAvatarDefinition(
    this.id,
    this.name,
    this.family,
    this.primary,
    this.accent,
  );

  final String id;
  final String name;
  final CueAvatarFamily family;
  final Color primary;
  final Color accent;
}

abstract final class CueAvatarCatalog {
  static const definitions = <CueAvatarDefinition>[
    CueAvatarDefinition(
      'ball_01',
      'Scarlet Red',
      CueAvatarFamily.ball,
      Color(0xFFE64242),
      Color(0xFFFFA0A0),
    ),
    CueAvatarDefinition(
      'ball_02',
      'Golden Yellow',
      CueAvatarFamily.ball,
      Color(0xFFF0C544),
      Color(0xFFFFF0A0),
    ),
    CueAvatarDefinition(
      'ball_03',
      'Emerald Green',
      CueAvatarFamily.ball,
      Color(0xFF15996C),
      Color(0xFF6BE2B1),
    ),
    CueAvatarDefinition(
      'ball_04',
      'Walnut Brown',
      CueAvatarFamily.ball,
      Color(0xFF87552D),
      Color(0xFFD3A271),
    ),
    CueAvatarDefinition(
      'ball_05',
      'Sapphire Blue',
      CueAvatarFamily.ball,
      Color(0xFF2868C8),
      Color(0xFF91C5FF),
    ),
    CueAvatarDefinition(
      'ball_06',
      'Rose Pink',
      CueAvatarFamily.ball,
      Color(0xFFD75A91),
      Color(0xFFFFB2D0),
    ),
    CueAvatarDefinition(
      'ball_07',
      'Onyx Black',
      CueAvatarFamily.ball,
      Color(0xFF555D5A),
      Color(0xFFC5D3CD),
    ),
    CueAvatarDefinition(
      'ball_08',
      'Ivory White',
      CueAvatarFamily.ball,
      Color(0xFFD8E5DE),
      Color(0xFFFFFFFF),
    ),
    CueAvatarDefinition(
      'cue_01',
      'Emerald Cue',
      CueAvatarFamily.cue,
      Color(0xFF08B887),
      Color(0xFF83F2CF),
    ),
    CueAvatarDefinition(
      'cue_02',
      'Copper Cue',
      CueAvatarFamily.cue,
      Color(0xFFC77A3F),
      Color(0xFFFFD59C),
    ),
    CueAvatarDefinition(
      'cue_03',
      'Azure Cue',
      CueAvatarFamily.cue,
      Color(0xFF3989D8),
      Color(0xFFA6D8FF),
    ),
    CueAvatarDefinition(
      'cue_04',
      'Violet Cue',
      CueAvatarFamily.cue,
      Color(0xFF8166C8),
      Color(0xFFD4B8FF),
    ),
    CueAvatarDefinition(
      'cue_05',
      'Crimson Cue',
      CueAvatarFamily.cue,
      Color(0xFFD24857),
      Color(0xFFFFA0A8),
    ),
    CueAvatarDefinition(
      'cue_06',
      'Jade Cue',
      CueAvatarFamily.cue,
      Color(0xFF2DA58A),
      Color(0xFF9CE7D3),
    ),
    CueAvatarDefinition(
      'cue_07',
      'Silver Cue',
      CueAvatarFamily.cue,
      Color(0xFF71827D),
      Color(0xFFE2ECE8),
    ),
    CueAvatarDefinition(
      'cue_08',
      'Midnight Cue',
      CueAvatarFamily.cue,
      Color(0xFF394C5F),
      Color(0xFF91B7D6),
    ),
    CueAvatarDefinition(
      'geometry_01',
      'Orbit',
      CueAvatarFamily.geometry,
      Color(0xFF18B990),
      Color(0xFF59DDB5),
    ),
    CueAvatarDefinition(
      'geometry_02',
      'Facet',
      CueAvatarFamily.geometry,
      Color(0xFF2A8C78),
      Color(0xFF91E0CC),
    ),
    CueAvatarDefinition(
      'geometry_03',
      'Vector',
      CueAvatarFamily.geometry,
      Color(0xFF4F7BD0),
      Color(0xFFA9C6FF),
    ),
    CueAvatarDefinition(
      'geometry_04',
      'Prism',
      CueAvatarFamily.geometry,
      Color(0xFF9661BF),
      Color(0xFFDDAEFF),
    ),
    CueAvatarDefinition(
      'geometry_05',
      'Comet',
      CueAvatarFamily.geometry,
      Color(0xFFD1843E),
      Color(0xFFFFD28A),
    ),
    CueAvatarDefinition(
      'geometry_06',
      'Tide',
      CueAvatarFamily.geometry,
      Color(0xFF2C9FB5),
      Color(0xFF99E5EC),
    ),
    CueAvatarDefinition(
      'geometry_07',
      'Flare',
      CueAvatarFamily.geometry,
      Color(0xFFC95362),
      Color(0xFFFFA5AC),
    ),
    CueAvatarDefinition(
      'geometry_08',
      'Monolith',
      CueAvatarFamily.geometry,
      Color(0xFF687974),
      Color(0xFFC8D7D1),
    ),
    CueAvatarDefinition(
      'emblem_01',
      'Ace',
      CueAvatarFamily.emblem,
      Color(0xFF0BAB80),
      Color(0xFFB4F5E0),
    ),
    CueAvatarDefinition(
      'emblem_02',
      'Champion',
      CueAvatarFamily.emblem,
      Color(0xFFD1A644),
      Color(0xFFFFE6A1),
    ),
    CueAvatarDefinition(
      'emblem_03',
      'Sentinel',
      CueAvatarFamily.emblem,
      Color(0xFF5786C8),
      Color(0xFFB5D6FF),
    ),
    CueAvatarDefinition(
      'emblem_04',
      'Vanguard',
      CueAvatarFamily.emblem,
      Color(0xFFBC5266),
      Color(0xFFFFBCC4),
    ),
    CueAvatarDefinition(
      'emblem_05',
      'Rival',
      CueAvatarFamily.emblem,
      Color(0xFF9166C5),
      Color(0xFFD9BDFF),
    ),
    CueAvatarDefinition(
      'emblem_06',
      'Tactician',
      CueAvatarFamily.emblem,
      Color(0xFF2E9E9A),
      Color(0xFF9DE8E2),
    ),
    CueAvatarDefinition(
      'emblem_07',
      'Striker',
      CueAvatarFamily.emblem,
      Color(0xFFC77B3E),
      Color(0xFFFFD4A1),
    ),
    CueAvatarDefinition(
      'emblem_08',
      'Legend',
      CueAvatarFamily.emblem,
      Color(0xFF6C8C78),
      Color(0xFFC1E4CE),
    ),
  ];

  static CueAvatarDefinition byId(String? id) => definitions.firstWhere(
    (definition) => definition.id == id,
    orElse: () => definitions[8],
  );
}

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({super.key, required this.avatarId, this.size = 48});

  final String? avatarId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final definition = CueAvatarCatalog.byId(avatarId);
    return Semantics(
      label: '${definition.name} avatar',
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _CueAvatarPainter(definition),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _CueAvatarPainter extends CustomPainter {
  const _CueAvatarPainter(this.definition);
  final CueAvatarDefinition definition;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final bounds = Offset.zero & size;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF10241E), Color(0xFF050B09)],
        ).createShader(bounds),
    );
    canvas.drawCircle(
      center,
      radius - 1,
      Paint()
        ..color = definition.primary.withAlpha(210)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, size.width * .035),
    );
    switch (definition.family) {
      case CueAvatarFamily.ball:
        _paintBall(canvas, center, radius);
      case CueAvatarFamily.cue:
        _paintCue(canvas, center, radius);
      case CueAvatarFamily.geometry:
        _paintGeometry(canvas, center, radius);
      case CueAvatarFamily.emblem:
        _paintEmblem(canvas, center, radius);
    }
  }

  void _paintBall(Canvas canvas, Offset center, double radius) {
    final r = radius * .59;
    canvas.drawCircle(
      center.translate(radius * .09, radius * .1),
      r,
      Paint()..color = Colors.black.withAlpha(105),
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.35, -.42),
          colors: [
            definition.accent,
            definition.primary,
            definition.primary.withAlpha(190),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );
    canvas.drawCircle(
      center.translate(-r * .25, -r * .31),
      r * .15,
      Paint()..color = Colors.white.withAlpha(120),
    );
    final text = TextPainter(
      text: TextSpan(
        text: definition.id.substring(5),
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * .32,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
  }

  void _paintCue(Canvas canvas, Offset center, double radius) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-math.pi / 4);
    final length = radius * 1.5;
    final start = Offset(-length / 2, 0);
    final end = Offset(length / 2, 0);
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = definition.accent.withAlpha(170)
        ..strokeWidth = radius * .17
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      start,
      end.translate(-radius * .12, 0),
      Paint()
        ..color = definition.primary
        ..strokeWidth = radius * .095
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      end,
      radius * .12,
      Paint()..color = const Color(0xFFF2EBDD),
    );
    canvas.drawCircle(start, radius * .14, Paint()..color = definition.accent);
    canvas.restore();
    canvas.drawCircle(
      center.translate(radius * .3, -radius * .26),
      radius * .18,
      Paint()..color = definition.primary,
    );
  }

  void _paintGeometry(Canvas canvas, Offset center, double radius) {
    final r = radius * .54;
    final path = Path();
    for (var i = 0; i < 6; i++) {
      final angle = -math.pi / 2 + i * math.pi / 3;
      final point = center + Offset(math.cos(angle), math.sin(angle)) * r;
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = definition.primary.withAlpha(50)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = definition.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .065,
    );
    canvas.drawLine(
      center.translate(-r * .65, 0),
      center.translate(r * .65, 0),
      Paint()
        ..color = definition.primary
        ..strokeWidth = radius * .09
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      center.translate(0, -r * .65),
      center.translate(0, r * .65),
      Paint()
        ..color = definition.accent.withAlpha(180)
        ..strokeWidth = radius * .07
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      center,
      radius * .13,
      Paint()..color = definition.primary,
    );
  }

  void _paintEmblem(Canvas canvas, Offset center, double radius) {
    final shield = Path()
      ..moveTo(center.dx, center.dy - radius * .62)
      ..lineTo(center.dx + radius * .48, center.dy - radius * .34)
      ..lineTo(center.dx + radius * .39, center.dy + radius * .28)
      ..lineTo(center.dx, center.dy + radius * .62)
      ..lineTo(center.dx - radius * .39, center.dy + radius * .28)
      ..lineTo(center.dx - radius * .48, center.dy - radius * .34)
      ..close();
    canvas.drawPath(shield, Paint()..color = definition.primary.withAlpha(75));
    canvas.drawPath(
      shield,
      Paint()
        ..color = definition.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * .065,
    );
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + i * math.pi / 5;
      final r = radius * (i.isEven ? .33 : .15);
      final point = center + Offset(math.cos(angle), math.sin(angle)) * r;
      if (i == 0) {
        star.moveTo(point.dx, point.dy);
      } else {
        star.lineTo(point.dx, point.dy);
      }
    }
    star.close();
    canvas.drawPath(star, Paint()..color = definition.accent);
  }

  @override
  bool shouldRepaint(_CueAvatarPainter oldDelegate) =>
      oldDelegate.definition != definition;
}
