/// Standard snooker ball values from the WPBSA rules.
enum SnookerBall { red, yellow, green, brown, blue, pink, black }

const colourSequence = <SnookerBall>[
  SnookerBall.yellow,
  SnookerBall.green,
  SnookerBall.brown,
  SnookerBall.blue,
  SnookerBall.pink,
  SnookerBall.black,
];

extension SnookerBallFacts on SnookerBall {
  int get points => switch (this) {
    SnookerBall.red => 1,
    SnookerBall.yellow => 2,
    SnookerBall.green => 3,
    SnookerBall.brown => 4,
    SnookerBall.blue => 5,
    SnookerBall.pink => 6,
    SnookerBall.black => 7,
  };

  String get label => switch (this) {
    SnookerBall.red => 'Red',
    SnookerBall.yellow => 'Yellow',
    SnookerBall.green => 'Green',
    SnookerBall.brown => 'Brown',
    SnookerBall.blue => 'Blue',
    SnookerBall.pink => 'Pink',
    SnookerBall.black => 'Black',
  };

  bool get isColour => this != SnookerBall.red;
}
