import 'dart:math';

import '../game/rules.dart'
    show congaHearts, congaMaxStones, congaRunaways, congaStoneEvery;
import 'catch_game.dart' show FruitKind, fruitKinds;

// Provisional tuning; adjust after playtests.

/// Cells per second: calm at first, noticeably faster with each fruit, up to
/// a cap (reached at the 22nd fruit).
const congaSpeedStart = 4.0;
const congaSpeedPerFruit = 0.2;
const congaSpeedCap = 8.4;

/// How long the line stands still after a bump.
const congaBumpPause = Duration(milliseconds: 1000);

/// Stones never appear this many cells straight ahead of Chigüi.
const congaStoneFreeAhead = 3;

/// Turns waiting for their step; more taps than this are ignored.
const congaMaxQueuedTurns = 2;

/// The board fills the screen, so its shape follows the screen's, but every
/// board has about this many cells so records compare.
const congaCells = 216;

/// No side of the board has fewer cells than this.
const congaMinSide = 8;

/// A board cell: column and row.
typedef Cell = (int, int);

/// Columns and rows of a board about [congaCells] cells big with nearly
/// square cells on a [width] x [height] area.
(int, int) congaBoardFor(double width, double height) {
  if (width <= 0 || height <= 0) return (12, 18);
  final rows = max(congaMinSide, (sqrt(congaCells * height / width)).round());
  final cols = max(congaMinSide, (congaCells / rows).round());
  return (cols, rows);
}

/// Directions in clockwise order on the screen: turning right adds one.
enum Heading {
  right(1, 0),
  down(0, 1),
  left(-1, 0),
  up(0, -1);

  const Heading(this.dx, this.dy);

  final int dx;
  final int dy;

  /// Radians as the screen draws them: 0 faces right, clockwise positive.
  double get angle => index * pi / 2;

  Heading turned(int side) => Heading.values[(index + side) % 4];
}

enum CongaEvent {
  /// Chigüi ate the fruit.
  ate,

  /// Hit a stone or bit the line, and a heart is gone.
  bump,

  /// The third bump: the round is over.
  fedUp,

  /// Not one free cell left: the round is over.
  full,
}

/// A capybara running away after a bump: where it was in the line (0 is
/// Chigüi, so followers start at 1), and the way it runs (a unit step).
typedef Runaway = ({Cell cell, int index, int dx, int dy});

/// "Conga": a snake-like game. Chigüi walks forward one cell at a time and
/// the player turns left or right; each fruit adds a capybara to the line.
/// Edges wrap. A bump never ends the round at once: it uses one of the
/// hearts and scares some capybaras away. Bumps and mistakes cost no coins.
class CongaGame {
  CongaGame({required this.cols, required this.rows, Random? random})
    : _random = random ?? Random() {
    line.add((cols ~/ 2, rows ~/ 2));
    // The first fruit is close, and needs a turn to reach.
    final dy = _random.nextBool() ? 2 : -2;
    fruit = _wrap(line.first.$1 + 3, line.first.$2 + dy);
    fruitKind = fruitKinds[_random.nextInt(fruitKinds.length)];
    previous = List.of(line);
  }

  final int cols;
  final int rows;
  final Random _random;

  /// Chigüi first, then the followers.
  final line = <Cell>[];

  /// Where each capybara of [line] was before the last step, for the screen
  /// to slide them from there by [progress]. The same as [line] while
  /// standing still.
  List<Cell> previous = const [];

  /// Where Chigüi faced before the last step.
  Heading previousHeading = Heading.right;

  /// The fruit eaten in the last step, for the screen to show it going into
  /// Chigüi's mouth.
  Cell? eaten;
  FruitKind? eatenKind;
  late Cell fruit;
  late FruitKind fruitKind;
  final stones = <Cell>[];
  Heading heading = Heading.right;
  final _turns = <int>[];

  /// Nothing moves until the first tap.
  bool started = false;
  bool over = false;
  bool full = false;
  int hearts = congaHearts;
  int fruitEaten = 0;

  /// Steps taken, for the legs to alternate.
  int steps = 0;

  /// The longest line (Chigüi included) at any moment of the round.
  int longest = 1;

  /// Seconds the line still stands after a bump.
  double pause = 0;

  /// Capybaras running away and the stone rolling away, from the last bump,
  /// for the screen to draw while the line is paused.
  List<Runaway> runaways = const [];
  Cell? rolling;
  Heading? rollingTowards;

  /// Chigüi bit its own line in the last bump (not a stone).
  bool bitSelf = false;

  double _owed = 0;

  int get length => line.length;
  bool get paused => pause > 0;

  /// How far (0 to 1) the line is from [previous] to [line].
  double get progress => over || paused ? 1 : _owed.clamp(0.0, 1.0);

  double get speed =>
      min(congaSpeedCap, congaSpeedStart + congaSpeedPerFruit * fruitEaten);

  Cell _wrap(int x, int y) =>
      ((x % cols + cols) % cols, (y % rows + rows) % rows);

  Cell _ahead(Cell from, Heading to, [int count = 1]) =>
      _wrap(from.$1 + to.dx * count, from.$2 + to.dy * count);

  void start() => started = true;

  /// Queues a turn: [side] is -1 (left) or 1 (right), relative to where
  /// Chigüi faces when the turn is made. Two quick taps are two turns on
  /// consecutive steps.
  void turn(int side) {
    if (over || _turns.length >= congaMaxQueuedTurns) return;
    _turns.add(side);
  }

  /// Advances the game by [seconds], returning what happened.
  List<CongaEvent> update(double seconds) {
    final events = <CongaEvent>[];
    if (!started || over) return events;
    var left = seconds;
    if (pause > 0) {
      final used = min(pause, left);
      pause -= used;
      left -= used;
      if (pause > 0) return events;
      runaways = const [];
      rolling = null;
    }
    _owed += left * speed;
    while (_owed >= 1 && !over && !paused) {
      _owed -= 1;
      events.addAll(step());
    }
    if (over || paused) _owed = 0;
    return events;
  }

  /// One step forward (after the oldest queued turn, if any).
  List<CongaEvent> step() {
    final before = List.of(line);
    previousHeading = heading;
    eaten = null;
    if (_turns.isNotEmpty) heading = heading.turned(_turns.removeAt(0));
    final next = _ahead(line.first, heading);
    final eating = next == fruit;
    final stone = stones.indexOf(next);

    if (stone >= 0) {
      stones.removeAt(stone);
      rolling = next;
      rollingTowards = heading;
      bitSelf = false;
      return _bump(
        from: max(1, length - congaRunaways),
      );
    }
    // The tail moves out of the way unless Chigüi grows this step.
    final bitten = line.indexOf(next);
    if (bitten > 0 && (eating || bitten < length - 1)) {
      bitSelf = true;
      return _bump(from: bitten);
    }

    steps++;
    line.insert(0, next);
    // A new follower appears where the tail was.
    previous = [
      for (var i = 0; i < line.length; i++)
        i < before.length ? before[i] : before.last,
    ];
    if (!eating) {
      line.removeLast();
      previous.removeLast();
      return const [];
    }
    eaten = fruit;
    eatenKind = fruitKind;
    fruitEaten++;
    longest = max(longest, length);
    final free = _freeCells();
    if (free.isEmpty) {
      over = full = true;
      return const [CongaEvent.ate, CongaEvent.full];
    }
    if (fruitEaten % congaStoneEvery == 0) _addStone();
    _newFruit();
    return const [CongaEvent.ate];
  }

  /// Chigüi stops, the capybaras from [from] to the end run away, and a
  /// heart is used.
  List<CongaEvent> _bump({required int from}) {
    runaways = [
      for (var i = from; i < length; i++) _runAway(i),
    ];
    line.removeRange(from, length);
    previous = List.of(line);
    previousHeading = heading;
    _turns.clear();
    pause = congaBumpPause.inMilliseconds / 1000;
    hearts--;
    if (hearts <= 0) {
      over = true;
      return const [CongaEvent.bump, CongaEvent.fedUp];
    }
    return const [CongaEvent.bump];
  }

  /// Capybara [i] runs away from the one ahead of it, in a straight line.
  Runaway _runAway(int i) {
    final ahead = line[i - 1];
    final cell = line[i];
    int unit(int a, int b, int size) {
      var d = b - a;
      if (d.abs() > 1) d -= d.sign * size;
      return d.sign;
    }

    return (
      cell: cell,
      index: i,
      dx: unit(ahead.$1, cell.$1, cols),
      dy: unit(ahead.$2, cell.$2, rows),
    );
  }

  bool _free(Cell cell) => !line.contains(cell) && !stones.contains(cell);

  void _newFruit() {
    final cells = _freeCells();
    fruit = cells[_random.nextInt(cells.length)];
    fruitKind = fruitKinds[_random.nextInt(fruitKinds.length)];
  }

  void _addStone() {
    // Always leave room for the next fruit.
    if (stones.length >= congaMaxStones || _freeCells().length < 3) return;
    // Ahead along where Chigüi goes now, and after a queued turn.
    final headings = [
      heading,
      if (_turns.isNotEmpty) heading.turned(_turns.first),
    ];
    final blocked = {
      fruit,
      for (final h in headings)
        for (var k = 1; k <= congaStoneFreeAhead; k++) _ahead(line.first, h, k),
    };
    final cells = [
      for (final cell in _freeCells())
        if (!blocked.contains(cell)) cell,
    ];
    if (cells.isEmpty) return;
    stones.add(cells[_random.nextInt(cells.length)]);
  }

  List<Cell> _freeCells() => [
    for (var y = 0; y < rows; y++)
      for (var x = 0; x < cols; x++)
        if (_free((x, y))) (x, y),
  ];
}
