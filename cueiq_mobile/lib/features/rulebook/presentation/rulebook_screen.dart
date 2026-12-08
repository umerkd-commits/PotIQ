import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../../core/widgets/potiq_page_background.dart';
import '../domain/rulebook_content.dart';

class RulebookScreen extends StatefulWidget {
  const RulebookScreen({super.key, this.mode = RulebookMode.standard});

  final RulebookMode mode;

  @override
  State<RulebookScreen> createState() => _RulebookScreenState();
}

class RulebookAppBarAction extends StatelessWidget {
  const RulebookAppBarAction({super.key, required this.mode});
  final RulebookMode mode;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'How to Play',
    icon: const Icon(Icons.menu_book_outlined),
    onPressed: () => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => RulebookScreen(mode: mode)),
    ),
  );
}

class _RulebookScreenState extends State<RulebookScreen> {
  late RulebookMode _mode = widget.mode;
  var _completeRules = false;

  @override
  void didUpdateWidget(covariant RulebookScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      _mode = widget.mode;
      _completeRules = false;
    }
  }

  void _select(RulebookMode mode) => setState(() => _mode = mode);

  @override
  Widget build(BuildContext context) {
    final book = RulebookLibrary.forMode(_mode);
    final sections = _completeRules ? book.completeRules : book.quickStart;
    return Scaffold(
      appBar: AppBar(
        title: const Text('How to Play'),
        actions: [
          IconButton(
            tooltip: 'Quick Start',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () => setState(() => _completeRules = false),
          ),
        ],
      ),
      body: PotiqPageBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
          children: [
            Text(
              book.mode.title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 5),
            Text(
              book.classification,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: PotiqColors.emerald),
            ),
            const SizedBox(height: 10),
            Text(book.intro, style: Theme.of(context).textTheme.bodyLarge),
            if (_mode == RulebookMode.doublesV1 ||
                _mode == RulebookMode.doublesV2) ...[
              const SizedBox(height: 14),
              _variantSelector(
                RulebookMode.doublesV1,
                RulebookMode.doublesV2,
                'Alternate Visit',
                'Alternate Shot',
              ),
            ],
            if (_mode == RulebookMode.shootoutTimed ||
                _mode == RulebookMode.shootoutUnlimited) ...[
              const SizedBox(height: 14),
              _variantSelector(
                RulebookMode.shootoutTimed,
                RulebookMode.shootoutUnlimited,
                'Timed',
                'Unlimited',
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Quick Start'),
                  selected: !_completeRules,
                  onSelected: (_) => setState(() => _completeRules = false),
                ),
                ChoiceChip(
                  label: const Text('Complete Rules'),
                  selected: _completeRules,
                  onSelected: (_) => setState(() => _completeRules = true),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final section in sections) _RuleSectionCard(section: section),
            _LearningDemo(mode: _mode),
            _FaqCard(mode: _mode),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, color: PotiqColors.emerald),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'This guide describes PotIQ’s current implementation. Referee decisions are left to the scorer; the app does not make those calls automatically. Examples are isolated demonstrations and are never saved as match data.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _variantSelector(
    RulebookMode first,
    RulebookMode second,
    String firstLabel,
    String secondLabel,
  ) => Wrap(
    spacing: 8,
    children: [
      ChoiceChip(
        label: Text(firstLabel),
        selected: _mode == first,
        onSelected: (_) => _select(first),
      ),
      ChoiceChip(
        label: Text(secondLabel),
        selected: _mode == second,
        onSelected: (_) => _select(second),
      ),
    ],
  );
}

class _RuleSectionCard extends StatelessWidget {
  const _RuleSectionCard({required this.section});
  final RulebookSection section;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(section.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 5),
          Text(section.summary),
          if (section.example != null) ...[
            const SizedBox(height: 9),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: PotiqColors.emeraldTint,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: PotiqColors.borderSubtle),
              ),
              child: Text(
                section.example!,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: PotiqColors.textPrimary),
              ),
            ),
          ],
          if (section.details.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              title: const Text('Details'),
              children: [
                for (final detail in section.details)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.check_circle_outline,
                            size: 16,
                            color: PotiqColors.emerald,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(detail)),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

class _LearningDemo extends StatelessWidget {
  const _LearningDemo({required this.mode});
  final RulebookMode mode;

  @override
  Widget build(BuildContext context) => switch (mode) {
    RulebookMode.points => const _PointsSettlementDemo(),
    RulebookMode.doublesV1 => const _RotationDemo(alternateOnPot: false),
    RulebookMode.doublesV2 => const _RotationDemo(alternateOnPot: true),
    RulebookMode.teamCentury => const _TeamCenturyDemo(),
    RulebookMode.shootoutTimed => const _ShootoutClockDemo(timed: true),
    RulebookMode.shootoutUnlimited => const _ShootoutClockDemo(timed: false),
    RulebookMode.standard => const _BallSequenceDemo(),
    RulebookMode.century => const _CenturyRespotDemo(),
  };
}

class _DemoCard extends StatelessWidget {
  const _DemoCard({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.play_circle_outline, color: PotiqColors.emerald),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: PotiqColors.emeraldTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'PRACTICE EXAMPLE · NOT SAVED',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: PotiqColors.emerald,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );
}

class _RotationDemo extends StatefulWidget {
  const _RotationDemo({required this.alternateOnPot});
  final bool alternateOnPot;
  @override
  State<_RotationDemo> createState() => _RotationDemoState();
}

class _RotationDemoState extends State<_RotationDemo> {
  int _shot = 0;
  static const rotation = ['A1', 'B1', 'A2', 'B2'];
  @override
  Widget build(BuildContext context) {
    final current = rotation[_shot % rotation.length];
    final actorIndex = rotation.indexOf(current);
    final next = widget.alternateOnPot
        ? (actorIndex + 2) % rotation.length
        : actorIndex;
    final nextActor = widget.alternateOnPot
        ? rotation[next]
        : rotation[(actorIndex + 1) % rotation.length];
    return _DemoCard(
      title: 'Player rotation',
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 7,
            children: [
              for (final (index, player) in rotation.indexed)
                Chip(
                  avatar: CircleAvatar(
                    backgroundColor: index == actorIndex
                        ? PotiqColors.emerald
                        : PotiqColors.surfaceRaised,
                    child: Text(
                      '${index + 1}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  label: Text(player),
                ),
            ],
          ),
          Text(
            'Current player: $current',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            widget.alternateOnPot
                ? 'After a pot, teammate $nextActor takes the next shot.'
                : 'After this visit ends, $nextActor is next.',
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => setState(() => _shot++),
            icon: const Icon(Icons.skip_next),
            label: Text(
              widget.alternateOnPot ? 'Simulate a pot' : 'End this visit',
            ),
          ),
        ],
      ),
    );
  }
}

class _TeamCenturyDemo extends StatefulWidget {
  const _TeamCenturyDemo();
  @override
  State<_TeamCenturyDemo> createState() => _TeamCenturyDemoState();
}

class _TeamCenturyDemoState extends State<_TeamCenturyDemo> {
  var _shot = 0;
  var _teamAScore = 0;
  var _teamBScore = 0;
  static const players = ['A1', 'B1', 'A2', 'B2'];
  @override
  Widget build(BuildContext context) {
    final player = players[_shot % players.length];
    return _DemoCard(
      title: 'Team contributions',
      child: Column(
        children: [
          Text('Target 100 · next at the table: $player'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _teamScore('Team A', _teamAScore)),
              const SizedBox(width: 8),
              Expanded(child: _teamScore('Team B', _teamBScore)),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => setState(() {
              if (player.startsWith('A')) {
                _teamAScore += 5;
              } else {
                _teamBScore += 5;
              }
              _shot++;
            }),
            icon: const Icon(Icons.sports_score),
            label: const Text('Record example blue pot · +5'),
          ),
          TextButton(
            onPressed: () => setState(() {
              _shot = 0;
              _teamAScore = 0;
              _teamBScore = 0;
            }),
            child: const Text('Reset example'),
          ),
        ],
      ),
    );
  }

  Widget _teamScore(String name, int score) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: PotiqColors.emeraldTint,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: PotiqColors.borderSubtle),
    ),
    child: Column(
      children: [
        Text(name),
        Text('$score', style: Theme.of(context).textTheme.headlineSmall),
      ],
    ),
  );
}

class _PointsSettlementDemo extends StatefulWidget {
  const _PointsSettlementDemo();
  @override
  State<_PointsSettlementDemo> createState() => _PointsSettlementDemoState();
}

class _PointsSettlementDemoState extends State<_PointsSettlementDemo> {
  int _players = 4;
  @override
  Widget build(BuildContext context) {
    final scores = List<int>.generate(_players, (index) => 50 - index * 10);
    final differences = [
      for (var index = 0; index < scores.length; index++)
        scores[index] - scores[(index + 1) % scores.length],
    ];
    const tPerPlayer = 5;
    return _DemoCard(
      title: 'Explore a frame settlement',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Number of example players'),
          Slider(
            min: 2,
            max: 6,
            divisions: 4,
            value: _players.toDouble(),
            label: '$_players',
            onChanged: (value) => setState(() => _players = value.round()),
          ),
          for (var index = 0; index < _players; index++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Player ${index + 1} · score ${scores[index]}'),
                  ),
                  Text(
                    _signed(differences[index]),
                    style: TextStyle(
                      color: differences[index] >= 0
                          ? PotiqColors.emerald
                          : PotiqColors.danger,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          const Divider(),
          Text(
            'T deduction: $tPerPlayer per player · T receives ${_players * tPerPlayer}',
          ),
          Text(
            'Player net after T: ${[for (final value in differences) _signed(value - tPerPlayer)].join('  ·  ')}',
          ),
          const SizedBox(height: 4),
          const Text(
            'The circular differences add to zero. T is accounted for separately.',
          ),
        ],
      ),
    );
  }
}

class _ShootoutClockDemo extends StatefulWidget {
  const _ShootoutClockDemo({required this.timed});
  final bool timed;
  @override
  State<_ShootoutClockDemo> createState() => _ShootoutClockDemoState();
}

class _ShootoutClockDemoState extends State<_ShootoutClockDemo> {
  int _remaining = 5;
  @override
  Widget build(BuildContext context) => _DemoCard(
    title: 'Shot-clock example',
    child: Column(
      children: [
        Text(
          widget.timed
              ? 'Match timer: running · shot: $_remaining s'
              : 'Match timer: Unlimited · shot: $_remaining s',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: _remaining / 15),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () => setState(() => _remaining = 15),
          icon: const Icon(Icons.sports_score),
          label: const Text('Demonstrate a legal pot · reset shot to 15'),
        ),
        const Text(
          'This demonstration does not start a real timer or play audio.',
        ),
      ],
    ),
  );
}

class _BallSequenceDemo extends StatefulWidget {
  const _BallSequenceDemo();
  @override
  State<_BallSequenceDemo> createState() => _BallSequenceDemoState();
}

class _BallSequenceDemoState extends State<_BallSequenceDemo> {
  int _step = 0;
  static const shots = [
    'Red · 1 point',
    'Colour · 2–7 points',
    'Red · 1 point',
    'Visit ends · next player',
  ];
  @override
  Widget build(BuildContext context) => _DemoCard(
    title: 'Follow a snooker sequence',
    child: Column(
      children: [
        for (var index = 0; index < shots.length; index++)
          ListTile(
            dense: true,
            leading: Icon(
              index <= _step
                  ? Icons.check_circle
                  : Icons.radio_button_unchecked,
              color: index <= _step
                  ? PotiqColors.emerald
                  : PotiqColors.textDisabled,
            ),
            title: Text(shots[index]),
          ),
        OutlinedButton(
          onPressed: () => setState(() => _step = (_step + 1) % shots.length),
          child: Text(
            _step == shots.length - 1
                ? 'Restart sequence'
                : 'Next example step',
          ),
        ),
      ],
    ),
  );
}

class _CenturyRespotDemo extends StatefulWidget {
  const _CenturyRespotDemo();
  @override
  State<_CenturyRespotDemo> createState() => _CenturyRespotDemoState();
}

class _CenturyRespotDemoState extends State<_CenturyRespotDemo> {
  bool _respotAll = true;
  @override
  Widget build(BuildContext context) => _DemoCard(
    title: 'Yellow pot · colour spots',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Choose the scorer’s recorded yellow decision:'),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('Respot all colours')),
            ButtonSegment(value: false, label: Text('Leave colours off')),
          ],
          selected: {_respotAll},
          onSelectionChanged: (selection) =>
              setState(() => _respotAll = selection.first),
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final (name, color) in const <(String, Color)>[
              ('Y', Color(0xFFFFD43B)),
              ('G', Color(0xFF008B55)),
              ('B', Color(0xFF1769D2)),
              ('P', Color(0xFFE77AA8)),
              ('K', Color(0xFF202622)),
            ])
              CircleAvatar(
                backgroundColor: color,
                child: Text(name, style: const TextStyle(color: Colors.white)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _respotAll ? 'All colours are shown back on their original spots.' : 'Colours remain off their spots; a separately potted colour returns to its spot.',
        ),
      ],
    ),
  );
}

class _FaqCard extends StatelessWidget {
  const _FaqCard({required this.mode});
  final RulebookMode mode;
  @override
  Widget build(BuildContext context) {
    final faqs = switch (mode) {
      RulebookMode.points => const [
        (
          'Does the planned frame count end the session?',
          'No. It is a target shown for planning; the scorer ends the match.',
        ),
        (
          'Is T part of the final club bill?',
          'No. T remains a separate points account and is excluded from the club bill.',
        ),
      ],
      RulebookMode.doublesV1 || RulebookMode.doublesV2 => const [
        (
          'What is the difference?',
          'Alternate Visit keeps the player at the table through the visit. Alternate Shot switches teammates after every successful pot.',
        ),
      ],
      RulebookMode.shootoutTimed || RulebookMode.shootoutUnlimited => const [
        (
          'Does a legal pot reset both clocks?',
          'No. It resets the 15-second shot clock only. The overall timer continues in Timed mode.',
        ),
      ],
      RulebookMode.century || RulebookMode.teamCentury => const [
        (
          'Are these Standard Snooker frames?',
          'No. Century and Team Century use their own target-scoring engines and match-end rules.',
        ),
      ],
      RulebookMode.standard => const [
        (
          'Does PotIQ decide referee calls automatically?',
          'No. The scorer records referee-dependent foul, miss, free-ball, touching-ball and re-rack decisions.',
        ),
      ],
    };
    return Card(
      child: ExpansionTile(
        title: const Text('Frequently asked questions'),
        children: [
          for (final (question, answer) in faqs)
            ListTile(
              title: Text(question),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(answer),
              ),
            ),
        ],
      ),
    );
  }
}

String _signed(int value) => value > 0 ? '+$value' : '$value';
