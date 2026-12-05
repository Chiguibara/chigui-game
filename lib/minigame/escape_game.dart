import 'dart:math';

import '../game/rules.dart'
    show escapeGoldenAim, escapeHearts, escapeLegendHearts;
import 'catch_game.dart' show FruitKind, fruitKinds;

// Provisional tuning; adjust after playtests.

/// The field in game units: a portrait column, Chigüi in the lower half.
const escapeWidth = 10.0;
const escapeHeight = 15.0;

/// Chigüi: speed in units per second, the hit circle's radius, and the
/// fruit: one throw every [escapeFireEvery] seconds while the button is held,
/// at most [escapeMaxShots] in the air.
const escapePlayerSpeed = 5.6;
const escapePlayerRadius = 0.38;
const escapeFireEvery = 0.3;
const escapeMaxShots = 3;
const escapeShotSpeed = 14.0;

/// The most fruit that can hit per second, however well Chigüi aims.
const escapeMaxHitRate = 1 / escapeFireEvery;

/// A bite or a fish costs a heart and this many seconds of blinking.
const escapeInvulnerable = 1.5;
const escapeLegendInvulnerable = 0.8;

/// A stage's waves keep coming until this much time has passed (with at
/// least [escapeMinEnemies] animals full or gone); then the boss comes.
/// With the banner, the boss' entrance and exit, a stage is never shorter
/// than three minutes on Normal.
const escapeMinWaveSeconds = 135.0;
const escapeMinEnemies = 40;

/// Even with perfect aim a boss fight lasts at least this long: its fruit
/// comes from the most fruit that can hit per second, a bit more at each
/// stage, and half as much again on Legend.
const escapeBossMinSeconds = 45.0;
const escapeBossHpScale = [1.0, 1.1, 1.2, 1.35];
const escapeLegendBossHp = 1.5;

/// How long the stage's name shows (the ground scrolls in the first part),
/// the boss' entrance and its happy exit, and the pause between waves.
const escapeStageIntro = 3.0;
const escapeScrollSeconds = 1.6;
const escapeBossEntrance = 2.5;
const escapeBossLeave = 2.6;
const escapeWaveGap = 1.2;

/// Difficulty: enemy speed and fire rise [escapeStagePace] per stage and
/// [escapeLapPace] per completed run (up to [escapeMaxLaps] runs), and
/// [escapeLegendPace] on Legend, which also sends [escapeLegendDivers]
/// times as many divers.
const escapeStagePace = 0.1;
const escapeLapPace = 0.15;
const escapeMaxLaps = 4;
const escapeLegendPace = 1.25;
const escapeLegendDivers = 1.6;

/// Divers: the base seconds between dives by stage (divided by the pace),
/// their speed, the chance a dive leads Chigüi's movement by [escapeDiveLead]
/// seconds, by stage. Formations speed up by up to [escapeThinSpeedUp] times
/// their pace as they thin out.
const escapeDiveEvery = [2.4, 2.2, 3.4, 3.2];
const escapeDiveSpeed = 4.8;
const escapeDiveLead = 0.6;
const escapeDiveLeadChance = [0.2, 0.5, 0.4, 0.4];
const escapeFormationSpeed = [2.0, 2.0, 1.6, 1.6];
const escapeThinSpeedUp = 2.0;

/// Birds: speed of their fish (times the pace), the angle they may miss by,
/// and the seconds between spits.
const escapeFishSpeed = 3.6;
const escapeFishSpread = 0.5;
const escapeSpitEvery = 3.6;

/// The warning before a boss attack lands.
const escapeTelegraph = 0.8;

/// Where the boss' chin is when it has come in (units from the top).
const escapeBossBottom = 6.0;

/// Chigüi's reach up the field: the lower half.
const escapeTop = escapeHeight / 2;

/// Fruit that fills each animal, and what it is worth.
const beastFruit = {
  Beast.lion: 2,
  Beast.hyena: 1,
  Beast.croc: 3,
  Beast.gull: 1,
  Beast.pelican: 2,
};
const beastPoints = {
  Beast.lion: 100,
  Beast.hyena: 100,
  Beast.croc: 150,
  Beast.gull: 50,
  Beast.pelican: 150,
};
const bossPoints = 1000;

const _beastRadius = {
  Beast.lion: 0.6,
  Beast.hyena: 0.55,
  Beast.croc: 0.65,
  Beast.gull: 0.55,
  Beast.pelican: 0.6,
};

/// Half the width of each boss' head and shoulders, where fruit hits.
const _bossHalfWidth = {
  Beast.lion: 3.6,
  Beast.hyena: 2.7,
  Beast.croc: 2.5,
  Beast.gull: 3.4,
};

enum Beast { lion, hyena, croc, gull, pelican }

enum Stage { zoo, forest, pond, pondMiddle }

/// The boss of each stage.
const stageBosses = [Beast.lion, Beast.hyena, Beast.croc, Beast.gull];

/// Fruit a boss needs: the most that can hit while the fight lasts at least
/// [escapeBossMinSeconds].
int escapeBossHp(int stage, {bool legend = false}) =>
    (escapeBossMinSeconds *
            escapeMaxHitRate *
            escapeBossHpScale[stage] *
            (legend ? escapeLegendBossHp : 1))
        .ceil();

enum BossAttack {
  pawSwipe,
  roar,
  reinforcements,
  laugh,
  charge,
  pack,
  jaws,
  tailSweep,
  alliedGulls,
  fishStorm,
  diveBomb,
  windGust,
}

/// Each boss' three attacks.
const bossAttacks = {
  Beast.lion: [
    BossAttack.pawSwipe,
    BossAttack.roar,
    BossAttack.reinforcements,
  ],
  Beast.hyena: [BossAttack.laugh, BossAttack.charge, BossAttack.pack],
  Beast.croc: [
    BossAttack.jaws,
    BossAttack.tailSweep,
    BossAttack.alliedGulls,
  ],
  Beast.gull: [
    BossAttack.fishStorm,
    BossAttack.diveBomb,
    BossAttack.windGust,
  ],
};

/// What a hazard looks like. The `warn…` kinds only show where something
/// is about to land and never hurt.
enum HazardKind {
  warnColumn,
  warnWave,
  warnLane,
  warnBubbles,
  warnEdge,
  warnGulls,
  warnWind,
  paw,
  roarWave,
  laugh,
  charge,
  pack,
  jaws,
  tail,
  fish,
  gullDive,
}

enum EscapePhase {
  /// The stage's name shows, and the ground scrolls in.
  intro,
  waves,
  boss,

  /// The boss is full and leaves happy.
  bossLeaves,

  /// Home at last.
  home,

  /// Out of hearts.
  over,
}

enum EnemyMode { formation, diving, flying, leaving }

enum EscapeEvent {
  thrown,

  /// Chigüi got bitten or hit by a fish.
  ouch,

  /// An animal is full and leaves happy.
  full,

  /// A boss appears or starts an attack.
  bossCall,

  /// A bird spits a fish.
  spit,
  bossFull,
  stageClear,
  home,
  gameOver,
}

/// A fruit in the air.
class Shot {
  Shot(this.kind, this.x, this.y);

  final FruitKind kind;
  double x;
  double y;
}

class Enemy {
  Enemy(this.beast, {required this.x, required this.y})
    : hp = beastFruit[beast]!;

  final Beast beast;
  double x;
  double y;

  /// Fruit still needed to fill it.
  int hp;
  EnemyMode mode = EnemyMode.formation;

  /// Seconds in the current mode.
  double age = 0;

  /// Place in the formation, from its middle top.
  double ox = 0;
  double oy = 0;

  /// The side a bird flies to or a full animal leaves for (-1 or 1).
  double dir = 1;

  /// Seconds before a bird spits.
  double shotIn = 0;

  /// Seconds left with its jaws open after a bite.
  double bite = 0;

  /// Left full (happy), rather than just gone.
  bool full = false;
  double aimX = 0;
  double startX = 0;
  double startY = 0;

  bool get hittable => mode != EnemyMode.leaving;
  double get radius => _beastRadius[beast]!;
}

/// Something that hurts, or warns of something about to: a rectangle (or a
/// circle when [round]) centered at [x], [y], moving with [vx], [vy]. It
/// shows and hurts once [delay] has run out, and goes when [life] has.
class Hazard {
  Hazard(
    this.kind, {
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.vx = 0,
    this.vy = 0,
    this.delay = 0,
    required this.life,
    this.round = false,
  }) : lifeStart = life;

  final HazardKind kind;
  double x;
  double y;
  final double w;
  final double h;
  final double vx;
  final double vy;
  double delay;
  double life;
  final double lifeStart;
  final bool round;

  bool get warning => kind.name.startsWith('warn');
  bool get harmful => !warning && delay <= 0;
  bool get visible => delay <= 0;
}

class Boss {
  Boss(this.beast, this.maxHp) : hp = maxHp;

  final Beast beast;
  final int maxHp;
  int hp;

  /// 0 to 1: coming in from the top.
  double enter = 0;

  /// Seconds since it came, for the swaying.
  double time = 0;

  /// How far through its sway it is (so a faster rate never makes it jump).
  double sway = 0;
  BossAttack? attack;
  BossAttack? last;

  /// Seconds left of the warning, of the whole attack, and until the next.
  double telegraph = 0;
  double busy = 0;
  double idle = 1.5;

  /// Seconds left of the flash from a hit.
  double hit = 0;

  /// Seconds since it was filled.
  double leave = 0;

  bool get defeated => hp <= 0;
  bool get hittable => enter >= 1 && !defeated;

  /// 0, 1, or 2: it gets faster below two thirds and one third of its fruit.
  int get phase => hp > maxHp * 0.66 ? 0 : (hp > maxHp * 0.33 ? 1 : 2);
  double get rate => const [1.0, 1.2, 1.45][phase];
  double get x => escapeWidth / 2 + sin(sway) * 1.5;
  double get halfWidth => _bossHalfWidth[beast]!;
  double get bottom =>
      escapeBossBottom -
      (1 - enter) * 7 -
      pow(min(1.0, leave / escapeBossLeave), 2) * 9;
}

typedef _Queued = ({double at, void Function() run});

/// "The Great Capyscape": Chigüi throws fruit up at the predators coming
/// down from the zoo to the pond; full animals leave happy (nobody gets
/// hurt). Four stages, each ending with a boss. The logic is deterministic
/// given the [Random], and time is stepped by the screen.
class EscapeGame {
  EscapeGame({
    Random? random,
    int startStage = 0,
    this.legend = false,
    this.lap = 0,
  }) : _random = random ?? Random(),
       stage = startStage,
       furthest = startStage,
       hearts = legend ? escapeLegendHearts : escapeHearts {
    _waveGap = escapeWaveGap;
  }

  final Random _random;
  final bool legend;

  /// Runs already completed (the first lap is 0).
  final int lap;

  int stage;

  /// The furthest stage of this run.
  int furthest;
  EscapePhase phase = EscapePhase.intro;

  /// Seconds in the phase, and in the waves of this stage.
  double phaseTime = 0;
  double stageTime = 0;
  double time = 0;

  /// The stage the ground scrolls away from at the start of a stage.
  int previousStage = 0;

  double px = escapeWidth / 2;
  double py = escapeHeight * 0.82;
  int _moveX = 0;
  int _moveY = 0;
  bool firing = false;
  double _cool = 0;

  int hearts;
  double invulnerable = 0;

  /// Seconds left of the hurt face.
  double hurt = 0;
  int score = 0;

  /// Animals full or gone in this stage.
  int resolved = 0;

  final shots = <Shot>[];
  final enemies = <Enemy>[];
  final hazards = <Hazard>[];
  Boss? boss;

  /// Fruit thrown at the boss, and how much of it hit anything, in this
  /// fight, and how it went in the last one.
  int fightThrown = 0;
  int fightHits = 0;
  double? lastAccuracy;

  /// A boss fight went with enough fruit on target.
  bool goldenAim = false;

  double _formationX = escapeWidth / 2;
  double _formationY = 0;
  double _formationDir = 1;
  double _formationTarget = 1.2;
  int _formationTotal = 0;
  double _diveIn = 3;
  double _waveGap = 0;
  int _wave = 0;
  double _windLeft = 0;
  double _windDir = 0;
  double _windPush = 0;
  double _end = 0;
  final _queue = <_Queued>[];

  bool get over => phase == EscapePhase.over;
  bool get won => phase == EscapePhase.home;
  bool get finished => over || won;
  Stage get stageKind => Stage.values[stage];

  /// How much faster everything is: by stage, lap, and difficulty.
  double get pace =>
      (1 + escapeStagePace * stage) *
      (1 + escapeLapPace * min(lap, escapeMaxLaps)) *
      (legend ? escapeLegendPace : 1);

  /// How far the new stage's ground has scrolled in, from 0 to 1.
  double get scroll => phase == EscapePhase.intro && stage != previousStage
      ? min(1.0, phaseTime / escapeScrollSeconds)
      : 1;

  /// Chigüi's aim: the part of the fruit thrown in the boss fight that hit.
  double get accuracy =>
      fightThrown == 0 ? 0 : min(1.0, fightHits / fightThrown);

  /// The held direction pad: each of [dx] and [dy] is -1, 0, or 1.
  void setMove(int dx, int dy) {
    _moveX = dx.clamp(-1, 1);
    _moveY = dy.clamp(-1, 1);
  }

  /// Advances the game by [seconds] in small steps, returning what happened.
  List<EscapeEvent> update(double seconds) {
    final events = <EscapeEvent>[];
    var left = seconds;
    while (left > 1e-9 && !over) {
      final h = min(left, 1 / 60);
      left -= h;
      step(h, events);
    }
    return events;
  }

  /// One small step of [dt] seconds.
  void step(double dt, List<EscapeEvent> events) {
    if (over) return;
    time += dt;
    phaseTime += dt;
    if (invulnerable > 0) invulnerable -= dt;
    if (hurt > 0) hurt -= dt;
    if (phase == EscapePhase.home) {
      px += (escapeWidth / 2 - px) * min(1.0, dt * 2);
      py += (escapeHeight * 0.7 - py) * min(1.0, dt * 2);
      return;
    }
    _movePlayer(dt, events);
    _runQueue();
    _moveShots(dt);
    switch (phase) {
      case EscapePhase.intro:
        if (phaseTime >= escapeStageIntro) {
          phase = EscapePhase.waves;
          phaseTime = 0;
        }
      case EscapePhase.waves:
        _waves(dt, events);
      case EscapePhase.boss:
        _bossStep(dt, events);
      case EscapePhase.bossLeaves:
        _bossLeaves(dt, events);
      case EscapePhase.home || EscapePhase.over:
        break;
    }
    _moveEnemies(dt, events);
    _moveHazards(dt);
    _collide(events);
  }

  // Chigüi.

  void _movePlayer(double dt, List<EscapeEvent> events) {
    var dx = _moveX.toDouble();
    var dy = _moveY.toDouble();
    if (dx != 0 && dy != 0) {
      dx *= sqrt1_2;
      dy *= sqrt1_2;
    }
    if (_windLeft > 0) {
      _windLeft -= dt;
      px += _windDir * _windPush * dt;
    }
    px = (px + dx * escapePlayerSpeed * dt).clamp(
      0.55,
      escapeWidth - 0.55,
    );
    py = (py + dy * escapePlayerSpeed * dt).clamp(
      escapeTop,
      escapeHeight - 0.6,
    );
    _cool -= dt;
    if (firing && _cool <= 0 && shots.length < escapeMaxShots) {
      _cool = escapeFireEvery;
      shots.add(
        Shot(fruitKinds[_random.nextInt(fruitKinds.length)], px, py - 0.5),
      );
      if (boss?.hittable ?? false) fightThrown++;
      events.add(EscapeEvent.thrown);
    }
  }

  void _moveShots(double dt) {
    for (final shot in shots) {
      shot.y -= escapeShotSpeed * dt;
    }
    shots.removeWhere((shot) => shot.y < -0.5);
  }

  void _hurt(List<EscapeEvent> events) {
    if (invulnerable > 0 || finished) return;
    hearts--;
    invulnerable = legend ? escapeLegendInvulnerable : escapeInvulnerable;
    hurt = 0.8;
    events.add(EscapeEvent.ouch);
    if (hearts <= 0) {
      phase = EscapePhase.over;
      events.add(EscapeEvent.gameOver);
    }
  }

  // Waves.

  void _waves(double dt, List<EscapeEvent> events) {
    stageTime += dt;
    final busy =
        enemies.any((e) => e.mode != EnemyMode.leaving) || _queue.isNotEmpty;
    if (busy) return;
    _waveGap -= dt;
    if (_waveGap > 0) return;
    _waveGap = escapeWaveGap;
    if (stageTime >= escapeMinWaveSeconds && resolved >= escapeMinEnemies) {
      _startBoss(events);
    } else {
      _spawnWave();
    }
  }

  /// The formation rows (one list of animals each) and the birds of the
  /// next wave of this stage.
  ({List<List<Beast>> rows, int birds}) _recipe() {
    final w = _wave;
    List<List<Beast>> rows(int count, int cols, List<Beast> kinds) => [
      for (var r = 0; r < count; r++)
        List.filled(cols, kinds[r % kinds.length]),
    ];
    switch (stage) {
      case 0:
        return (
          rows: rows(min(2 + w ~/ 3, 4), 5, [Beast.lion, Beast.hyena]),
          birds: 0,
        );
      case 1:
        return (
          rows: rows(min(3 + w ~/ 4, 4), 5, [Beast.hyena, Beast.lion]),
          birds: 0,
        );
      case 2:
        return w.isEven
            ? (rows: rows(min(2 + w ~/ 4, 3), 4, [Beast.croc]), birds: 2)
            : (rows: rows(1, 3, [Beast.croc]), birds: min(3 + w ~/ 4, 5));
      default:
        return w.isEven
            ? (rows: rows(1, 3, [Beast.croc]), birds: min(4 + w ~/ 4, 6))
            : (rows: rows(min(2 + w ~/ 6, 3), 4, [Beast.croc]), birds: 3);
    }
  }

  void _spawnWave() {
    final recipe = _recipe();
    _wave++;
    final rows = recipe.rows;
    _formationTotal = 0;
    _formationX = escapeWidth / 2;
    _formationDir = _random.nextBool() ? 1 : -1;
    _formationTarget = 1.3;
    _formationY = -rows.length * 1.6 - 0.6;
    for (var r = 0; r < rows.length; r++) {
      final cols = rows[r].length;
      // Crocodiles are long: they need more room.
      final big = rows[r].first == Beast.croc;
      for (var c = 0; c < cols; c++) {
        final e = Enemy(rows[r][c], x: 0, y: 0)
          ..ox = (c - (cols - 1) / 2) * (big ? 1.8 : 1.5)
          ..oy = r * (big ? 1.6 : 1.05);
        enemies.add(e);
        _formationTotal++;
      }
    }
    _syncFormation();
    _diveIn = _diveEvery;
    for (var i = 0; i < recipe.birds; i++) {
      final fromLeft = i.isEven;
      enemies.add(
        Enemy(
            stage == 3 && i % 3 != 0 || stage == 2 && i.isOdd
                ? Beast.pelican
                : Beast.gull,
            x: fromLeft ? -1.0 - i * 1.2 : escapeWidth + 1.0 + i * 1.2,
            y: 1.3 + (i % 3) * 1.0,
          )
          ..mode = EnemyMode.flying
          ..dir = fromLeft ? 1 : -1
          ..shotIn = 2 + _random.nextDouble() * 3,
      );
    }
  }

  double get _diveEvery =>
      escapeDiveEvery[stage] / pace / (legend ? escapeLegendDivers : 1);

  Iterable<Enemy> get _members =>
      enemies.where((e) => e.mode == EnemyMode.formation);

  void _syncFormation() {
    for (final e in _members) {
      e.x = _formationX + e.ox;
      e.y = _formationY + e.oy;
    }
  }

  void _moveFormation(double dt) {
    final members = _members.toList();
    if (members.isEmpty) return;
    final thin = 1 - members.length / _formationTotal;
    final speed =
        escapeFormationSpeed[stage] *
        pace *
        (1 + (escapeThinSpeedUp - 1) * thin);
    if (_formationY < _formationTarget) {
      _formationY = min(_formationTarget, _formationY + 3 * dt);
    }
    _formationX += _formationDir * speed * dt;
    final left = members.map((e) => _formationX + e.ox).reduce(min) - 0.55;
    final right = members.map((e) => _formationX + e.ox).reduce(max) + 0.55;
    if (left < 0.2 || right > escapeWidth - 0.2) {
      _formationX += left < 0.2 ? 0.2 - left : escapeWidth - 0.2 - right;
      _formationDir = -_formationDir;
      _formationTarget += 0.55;
    }
    _syncFormation();
    // A formation that gets too close to Chigüi gives up and goes.
    if (members.map((e) => e.y).reduce(max) > escapeTop + 3) {
      for (final e in members) {
        _leave(e, full: false);
      }
    }
  }

  void _leave(Enemy e, {required bool full}) {
    if (e.mode == EnemyMode.leaving) return;
    e.mode = EnemyMode.leaving;
    e.age = 0;
    e.full = full;
    e.dir = e.x < escapeWidth / 2 ? -1 : 1;
    resolved++;
  }

  void _startDive() {
    final candidates = _members
        .where((e) => e.beast != Beast.gull && e.beast != Beast.pelican)
        .toList();
    if (candidates.isEmpty) return;
    final e = candidates[_random.nextInt(candidates.length)];
    e.mode = EnemyMode.diving;
    e.age = 0;
    e.startX = e.x;
    e.startY = e.y;
    // Some dives lead Chigüi: they aim where Chigüi is heading.
    final lead = _random.nextDouble() < escapeDiveLeadChance[stage];
    e.aimX = (px + (lead ? _moveX * escapePlayerSpeed * escapeDiveLead : 0))
        .clamp(0.5, escapeWidth - 0.5);
  }

  // Everyone who moves on their own.

  void _moveEnemies(double dt, List<EscapeEvent> events) {
    if (phase == EscapePhase.waves) {
      _moveFormation(dt);
      _diveIn -= dt;
      if (_diveIn <= 0) {
        _diveIn = _diveEvery;
        _startDive();
      }
    }
    for (final e in List.of(enemies)) {
      e.age += dt;
      if (e.bite > 0) e.bite -= dt;
      switch (e.mode) {
        case EnemyMode.formation:
          break;
        case EnemyMode.diving:
          _dive(e, dt);
        case EnemyMode.flying:
          _fly(e, dt, events);
        case EnemyMode.leaving:
          // First it turns round, then it trots off, getting quicker.
          if (e.age > 0.35) e.x += e.dir * (2 + 7 * (e.age - 0.35)) * dt;
      }
    }
    enemies.removeWhere(
      (e) =>
          e.y > escapeHeight + 1.5 ||
          (e.mode == EnemyMode.leaving &&
              (e.x < -2 || e.x > escapeWidth + 2 || e.age > 3.5)),
    );
  }

  void _dive(Enemy e, double dt) {
    // A moment to wind up (it shakes), then straight at where Chigüi was.
    const windUp = 0.6;
    if (e.age < windUp) return;
    final speed = escapeDiveSpeed * pace;
    final t = e.age - windUp;
    final total = escapeHeight + 2 - e.startY;
    e.y += speed * dt;
    final along = ((e.y - e.startY) / total).clamp(0.0, 1.0);
    e.x = e.startX + (e.aimX - e.startX) * along + sin(t * 4) * 0.4 * along;
    if (e.y > escapeHeight + 1.2) {
      e.mode = EnemyMode.leaving;
      e.full = false;
      resolved++;
      e.y = escapeHeight + 2;
    }
  }

  void _fly(Enemy e, double dt, List<EscapeEvent> events) {
    e.x += e.dir * 2.4 * pace * dt;
    if ((e.dir > 0 && e.x > escapeWidth + 0.9) || (e.dir < 0 && e.x < -0.9)) {
      e.dir = -e.dir;
      e.y = min(6.0, e.y + 0.8);
    }
    if (e.age > 18) {
      _leave(e, full: false);
      return;
    }
    e.shotIn -= dt;
    if (e.shotIn <= 0 && e.x > 0.3 && e.x < escapeWidth - 0.3) {
      e.shotIn = (escapeSpitEvery + _random.nextDouble() * 0.8) / pace;
      _aimedFish(
        e.x,
        e.y + 0.5,
        escapeFishSpeed * pace,
        error: escapeFishSpread,
      );
      events.add(EscapeEvent.spit);
    }
  }

  /// A fish from ([x], [y]) at Chigüi, off by up to [error] radians.
  void _aimedFish(double x, double y, double speed, {double error = 0}) {
    final angle =
        atan2(py - y, px - x) + (_random.nextDouble() * 2 - 1) * error;
    _fish(x, y, angle, speed);
  }

  void _fish(double x, double y, double angle, double speed) => hazards.add(
    Hazard(
      HazardKind.fish,
      x: x,
      y: y,
      w: 0.6,
      h: 0.6,
      vx: cos(angle) * speed,
      vy: sin(angle) * speed,
      life: 8,
      round: true,
    ),
  );

  // Boss.

  void _startBoss(List<EscapeEvent> events) {
    boss = Boss(stageBosses[stage], escapeBossHp(stage, legend: legend));
    phase = EscapePhase.boss;
    phaseTime = 0;
    fightThrown = 0;
    fightHits = 0;
    events.add(EscapeEvent.bossCall);
  }

  void _bossStep(double dt, List<EscapeEvent> events) {
    final b = boss!;
    b.time += dt;
    b.sway += dt * 0.6 * b.rate;
    if (b.hit > 0) b.hit -= dt;
    if (b.enter < 1) {
      b.enter = min(1.0, b.enter + dt / escapeBossEntrance);
      return;
    }
    final attack = b.attack;
    if (attack == null) {
      b.idle -= dt;
      if (b.idle <= 0) _beginAttack(b, events);
      return;
    }
    if (b.telegraph > 0) b.telegraph -= dt;
    b.busy -= dt;
    if (b.busy <= 0) {
      b.attack = null;
      b.idle = 2.0 / b.rate;
    }
  }

  void _beginAttack(Boss b, List<EscapeEvent> events) {
    final options = [
      for (final a in bossAttacks[b.beast]!)
        if (a != b.last) a,
    ];
    final attack = options[_random.nextInt(options.length)];
    b.attack = b.last = attack;
    b.telegraph = escapeTelegraph;
    _end = escapeTelegraph;
    _launch(b, attack);
    b.busy = _end;
    events.add(EscapeEvent.bossCall);
  }

  void _add(Hazard h) {
    hazards.add(h);
    _end = max(_end, h.delay + h.life);
  }

  /// Runs [run] in [seconds], as part of the attack in progress.
  void _later(double seconds, void Function() run) {
    _queue.add((at: time + seconds, run: run));
    _end = max(_end, seconds);
  }

  void _runQueue() {
    for (final item in _queue.where((q) => q.at <= time).toList()) {
      _queue.remove(item);
      item.run();
    }
  }

  double _aimedX([double spread = 0]) =>
      (px + (_random.nextDouble() * 2 - 1) * spread).clamp(
        1.2,
        escapeWidth - 1.2,
      );

  void _warn(
    HazardKind kind,
    double x,
    double y,
    double w,
    double h, {
    double delay = 0,
  }) => _add(
    Hazard(
      kind,
      x: x,
      y: y,
      w: w,
      h: h,
      delay: delay,
      life: escapeTelegraph,
    ),
  );

  /// Puts the hazards (and warnings) of [attack] on the field; they start
  /// after the warning. Repeats and speed grow as the boss tires.
  void _launch(Boss b, BossAttack attack) {
    final n = 1 + b.phase;
    final r = b.rate * pace;
    const d = escapeTelegraph;
    final bottom = b.bottom;
    const h = escapeHeight;
    const w = escapeWidth;
    switch (attack) {
      case BossAttack.pawSwipe:
        for (var i = 0; i < n; i++) {
          final x = _aimedX(i == 0 ? 0 : 3);
          final t = i * 0.65;
          _warn(
            HazardKind.warnColumn,
            x,
            (bottom + h) / 2,
            1.9,
            h - bottom,
            delay: t,
          );
          _add(
            Hazard(
              HazardKind.paw,
              x: x,
              y: bottom + 0.4,
              w: 1.9,
              h: 2.6,
              vy: 21 * r,
              delay: d + t,
              life: (h - bottom + 2) / (21 * r),
            ),
          );
        }
      case BossAttack.roar:
        final gap = b.phase == 2 ? 2.8 : 3.0;
        final v = 4.6 * r;
        final spacing = 1.5 / b.rate;
        var gx = _aimedX();
        _warn(HazardKind.warnWave, gx, bottom + 0.5, gap, 0.9);
        for (var i = 0; i < 2 + b.phase; i++) {
          if (i > 0) {
            final shift =
                (2 + _random.nextDouble() * 1.2) *
                (_random.nextBool() ? 1 : -1);
            gx = (gx + shift).clamp(gap / 2 + 0.8, w - gap / 2 - 0.8);
          }
          final left = gx - gap / 2;
          final right = w - (gx + gap / 2);
          for (final (cx, width) in [
            (left / 2, left),
            (gx + gap / 2 + right / 2, right),
          ]) {
            _add(
              Hazard(
                HazardKind.roarWave,
                x: cx,
                y: bottom + 0.4,
                w: width,
                h: 0.8,
                vy: v,
                delay: d + i * spacing,
                life: (h - bottom + 1.5) / v,
              ),
            );
          }
        }
      case BossAttack.reinforcements:
        _later(d, () {
          for (var k = 0; k < 2 + b.phase; k++) {
            final x = (b.x + (k - (1 + b.phase) / 2) * 2.4).clamp(0.8, w - 0.8);
            enemies.add(
              Enemy(Beast.hyena, x: x, y: bottom + 0.3)
                ..mode = EnemyMode.diving
                ..startX = x
                ..startY = bottom + 0.3
                ..aimX = px,
            );
          }
        });
      case BossAttack.laugh:
        final rays = 5 + b.phase;
        final step = 1.6 / (rays - 1);
        for (var v = 0; v < n; v++) {
          _later(d + v * 0.9 / b.rate, () {
            final base = atan2(py - bottom, px - b.x);
            for (var k = 0; k < rays; k++) {
              final a =
                  base + (k - (rays - 1) / 2) * step + (v.isOdd ? step / 2 : 0);
              hazards.add(
                Hazard(
                  HazardKind.laugh,
                  x: b.x,
                  y: bottom,
                  w: 0.9,
                  h: 0.9,
                  vx: cos(a) * 5 * r,
                  vy: sin(a) * 5 * r,
                  life: 5,
                  round: true,
                ),
              );
            }
          });
        }
      case BossAttack.charge:
        final down = 17 * r;
        final up = 11 * r;
        final dist = h - 2.6 - bottom;
        final downT = dist / down;
        final upT = dist / up;
        for (var i = 0; i < (b.phase == 2 ? 2 : 1); i++) {
          final t = i * (downT + upT + 0.5);
          _warn(
            HazardKind.warnColumn,
            w / 2,
            (bottom + h) / 2,
            3.6,
            h - bottom,
            delay: t,
          );
          _add(
            Hazard(
              HazardKind.charge,
              x: w / 2,
              y: bottom + 1.4,
              w: 3.4,
              h: 3.2,
              vy: down,
              delay: d + t,
              life: downT,
            ),
          );
          _add(
            Hazard(
              HazardKind.charge,
              x: w / 2,
              y: bottom + 1.4 + dist,
              w: 3.4,
              h: 3.2,
              vy: -up,
              delay: d + t + downT,
              life: upT,
            ),
          );
        }
      case BossAttack.pack:
        final count = 4 + b.phase;
        const spacing = 2.4;
        final speed = 5.4 * r;
        final first = 8.2 + _random.nextDouble() * 3.8;
        final firstDir = _random.nextBool() ? 1.0 : -1.0;
        for (var lane = 0; lane < (b.phase >= 1 ? 2 : 1); lane++) {
          final dir = lane == 0 ? firstDir : -firstDir;
          final y = lane == 0
              ? first
              : (first < 10 ? first + 2.6 : first - 2.6);
          final t = lane * 1.0;
          _warn(HazardKind.warnLane, w / 2, y, w, 1.4, delay: t);
          for (var i = 0; i < count; i++) {
            _add(
              Hazard(
                HazardKind.pack,
                x: dir > 0 ? -0.8 - i * spacing : w + 0.8 + i * spacing,
                y: y,
                w: 1.0,
                h: 1.0,
                vx: dir * speed,
                delay: d + t,
                life: (w + 2 + count * spacing) / speed,
                round: true,
              ),
            );
          }
        }
      case BossAttack.jaws:
        for (var i = 0; i < n; i++) {
          final x = _aimedX(i == 0 ? 0 : 2.5);
          final y = (py + (i == 0 ? 0 : _random.nextDouble() * 1.5 - 0.75))
              .clamp(8.0, h - 1.4);
          final t = i * 0.8;
          _warn(HazardKind.warnBubbles, x, y, 2.4, 2.4, delay: t);
          _add(
            Hazard(
              HazardKind.jaws,
              x: x,
              y: y,
              w: 2.4,
              h: 2.2,
              delay: d + t,
              life: 0.4,
            ),
          );
        }
      case BossAttack.tailSweep:
        final gapH = b.phase == 2 ? 3.0 : 3.4;
        for (var i = 0; i < n; i++) {
          final dir = i.isEven ? 1.0 : -1.0;
          final gapY = 8.8 + _random.nextDouble() * 4.0;
          final top = gapY - gapH / 2 - bottom;
          final low = h - (gapY + gapH / 2);
          final vx = dir * 6.2 * r;
          final t = i * 1.7;
          _warn(
            HazardKind.warnEdge,
            dir > 0 ? 0.6 : w - 0.6,
            (bottom + h) / 2,
            1.2,
            h - bottom,
            delay: t,
          );
          for (final (cy, height) in [
            (bottom + top / 2, top),
            (h - low / 2, low),
          ]) {
            _add(
              Hazard(
                HazardKind.tail,
                x: dir > 0 ? -1.0 : w + 1.0,
                y: cy,
                w: 1.8,
                h: height,
                vx: vx,
                delay: d + t,
                life: (w + 2) / vx.abs(),
              ),
            );
          }
        }
      case BossAttack.alliedGulls:
        final count = 7 + 3 * b.phase;
        final every = 0.38 / b.rate;
        _add(
          Hazard(
            HazardKind.warnGulls,
            x: w / 2,
            y: 0.9,
            w: w,
            h: 1.2,
            life: d + count * every,
          ),
        );
        for (var k = 0; k < count; k++) {
          _later(d + k * every, () {
            final x = k % 3 == 0 ? px : 0.8 + _random.nextDouble() * (w - 1.6);
            hazards.add(
              Hazard(
                HazardKind.fish,
                x: x,
                y: 0.9,
                w: 0.6,
                h: 0.6,
                vy: 6.2 * r,
                life: 4,
                round: true,
              ),
            );
          });
        }
      case BossAttack.fishStorm:
        final rays = 7 + 2 * b.phase;
        final step = 1.8 / (rays - 1);
        for (var v = 0; v < n; v++) {
          _later(d + v / b.rate, () {
            for (var k = 0; k < rays; k++) {
              _fish(
                b.x,
                bottom,
                pi / 2 + (k - (rays - 1) / 2) * step + (v.isOdd ? step / 2 : 0),
                5.2 * r,
              );
            }
          });
        }
      case BossAttack.diveBomb:
        for (var i = 0; i < n; i++) {
          final x = _aimedX(i == 0 ? 0 : 3);
          final t = i * 1.0;
          _warn(
            HazardKind.warnColumn,
            x,
            (bottom + h) / 2,
            2.8,
            h - bottom,
            delay: t,
          );
          _add(
            Hazard(
              HazardKind.gullDive,
              x: x,
              y: bottom + 1.2,
              w: 2.6,
              h: 3.0,
              vy: 22 * r,
              delay: d + t,
              life: (h + 3 - bottom) / (22 * r),
            ),
          );
        }
      case BossAttack.windGust:
        final dir = _random.nextBool() ? 1.0 : -1.0;
        final length = 1.8 + 0.3 * b.phase;
        _warn(
          HazardKind.warnWind,
          dir > 0 ? 0.8 : w - 0.8,
          (bottom + h) / 2,
          1.4,
          h - bottom,
        );
        _later(d, () {
          _windLeft = length;
          _windDir = dir;
          _windPush = 3.6 * b.rate;
        });
        for (var k = 0; k < 2 + b.phase; k++) {
          _later(d + 0.4 + k * 0.6, () {
            _aimedFish(b.x, bottom, 4.8 * r);
          });
        }
        _later(d + length, () {});
    }
  }

  void _bossLeaves(double dt, List<EscapeEvent> events) {
    final b = boss!;
    b.leave += dt;
    if (b.leave < escapeBossLeave) return;
    boss = null;
    if (stage >= Stage.values.length - 1) {
      phase = EscapePhase.home;
      phaseTime = 0;
      shots.clear();
      events.add(EscapeEvent.home);
      return;
    }
    previousStage = stage;
    stage++;
    furthest = max(furthest, stage);
    phase = EscapePhase.intro;
    phaseTime = 0;
    stageTime = 0;
    resolved = 0;
    _wave = 0;
    _waveGap = escapeWaveGap;
    events.add(EscapeEvent.stageClear);
  }

  void _fillBoss(Boss b, List<EscapeEvent> events) {
    score += bossPoints;
    lastAccuracy = accuracy;
    if (accuracy >= escapeGoldenAim) goldenAim = true;
    hazards.clear();
    _queue.clear();
    _windLeft = 0;
    for (final e in enemies) {
      _leave(e, full: false);
    }
    b.attack = null;
    phase = EscapePhase.bossLeaves;
    phaseTime = 0;
    events.add(EscapeEvent.bossFull);
  }

  // Hazards.

  void _moveHazards(double dt) {
    for (final h in hazards) {
      if (h.delay > 0) {
        h.delay -= dt;
        continue;
      }
      h.life -= dt;
      if (!h.warning) {
        h.x += h.vx * dt;
        h.y += h.vy * dt;
      }
    }
    hazards.removeWhere(
      (h) =>
          h.life <= 0 ||
          (h.delay <= 0 && (h.x < -4 || h.x > escapeWidth + 4)) ||
          h.y > escapeHeight + 4 ||
          h.y < -6,
    );
  }

  bool _touches(Hazard h) {
    if (h.round) {
      return (h.x - px) * (h.x - px) + (h.y - py) * (h.y - py) <
          pow(h.w / 2 + escapePlayerRadius, 2);
    }
    final dx = max((px - h.x).abs() - h.w / 2, 0.0);
    final dy = max((py - h.y).abs() - h.h / 2, 0.0);
    return dx * dx + dy * dy < escapePlayerRadius * escapePlayerRadius;
  }

  // Hits.

  void _collide(List<EscapeEvent> events) {
    // Fruit against animals and the boss.
    for (final shot in List.of(shots)) {
      Enemy? target;
      for (final e in enemies) {
        if (!e.hittable) continue;
        final dx = e.x - shot.x;
        final dy = e.y - shot.y;
        if (dx * dx + dy * dy < (e.radius + 0.2) * (e.radius + 0.2)) {
          target = e;
          break;
        }
      }
      if (target != null) {
        shots.remove(shot);
        fightHits++;
        target.hp--;
        if (target.hp <= 0) {
          score += beastPoints[target.beast]!;
          _leave(target, full: true);
          events.add(EscapeEvent.full);
        }
        continue;
      }
      final b = boss;
      if (b != null &&
          b.hittable &&
          shot.y <= b.bottom &&
          (shot.x - b.x).abs() <= b.halfWidth) {
        shots.remove(shot);
        fightHits++;
        b.hit = 0.12;
        b.hp--;
        if (b.defeated) _fillBoss(b, events);
      }
    }
    if (finished) return;
    // Bites and fish on Chigüi.
    for (final e in enemies) {
      if (!e.hittable || (e.mode == EnemyMode.diving && e.age < 0.6)) continue;
      final dx = e.x - px;
      final dy = e.y - py;
      final reach = e.radius + escapePlayerRadius;
      if (dx * dx + dy * dy < reach * reach && invulnerable <= 0) {
        e.bite = 0.6;
        _hurt(events);
      }
    }
    for (final h in List.of(hazards)) {
      if (h.harmful && _touches(h) && invulnerable <= 0) {
        if (h.kind == HazardKind.fish || h.kind == HazardKind.laugh) {
          hazards.remove(h);
        }
        _hurt(events);
      }
    }
  }
}
