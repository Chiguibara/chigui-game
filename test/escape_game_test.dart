import 'dart:math';

import 'package:chigui_game/game/rules.dart';
import 'package:chigui_game/minigame/escape_game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  EscapeGame newGame({
    int seed = 1,
    int startStage = 0,
    bool legend = false,
    int lap = 0,
  }) => EscapeGame(
    random: Random(seed),
    startStage: startStage,
    legend: legend,
    lap: lap,
  );

  /// A game past its banner, with the waves running.
  EscapeGame inWaves({int stage = 0, bool legend = false, int lap = 0}) {
    final game = newGame(startStage: stage, legend: legend, lap: lap);
    game.update(escapeStageIntro + 0.1);
    expect(game.phase, EscapePhase.waves);
    return game;
  }

  /// Steps [seconds] in frames of 1/30.
  List<EscapeEvent> run(EscapeGame game, double seconds) {
    final events = <EscapeEvent>[];
    for (var t = 0.0; t < seconds; t += 1 / 30) {
      events.addAll(game.update(1 / 30));
    }
    return events;
  }

  /// A winded-up animal that stays where it is (its wind-up never ends).
  Enemy still(EscapeGame game, Beast beast, double x, double y) {
    final e = Enemy(beast, x: x, y: y)
      ..mode = EnemyMode.diving
      ..startX = x
      ..startY = y;
    game.enemies.add(e);
    return e;
  }

  /// Throws fruit at [e] until it is full, keeping it still.
  int throwsToFill(EscapeGame game, Enemy e) {
    var thrown = 0;
    game.px = e.x;
    game.firing = true;
    for (var i = 0; i < 600 && e.mode != EnemyMode.leaving; i++) {
      e.age = 0;
      e.y = e.startY;
      thrown += game
          .update(1 / 60)
          .where((v) => v == EscapeEvent.thrown)
          .length;
    }
    game.firing = false;
    return thrown;
  }

  /// A bot that never dies and always shoots under whatever is nearest.
  void bot(EscapeGame game) {
    game.hearts = 100000;
    game.firing = true;
    double? target;
    final boss = game.boss;
    if (boss != null) {
      target = boss.x;
    } else {
      final live = game.enemies.where((e) => e.hittable && e.y < game.py);
      if (live.isNotEmpty) {
        target = live.reduce((a, b) => a.y > b.y ? a : b).x;
      }
    }
    final dx = (target ?? escapeWidth / 2) - game.px;
    game.setMove(dx.abs() < 0.15 ? 0 : dx.sign.toInt(), 0);
  }

  test('Chigüi stays in the lower half, and diagonals are no faster', () {
    final game = newGame()..hearts = 100000;
    game.setMove(1, 0);
    game.update(10);
    expect(game.px, closeTo(escapeWidth - 0.55, 1e-9));
    game.setMove(-1, -1);
    game.update(10);
    expect(game.px, closeTo(0.55, 1e-9));
    expect(game.py, closeTo(escapeTop, 1e-9));
    game.setMove(0, 1);
    game.update(10);
    expect(game.py, closeTo(escapeHeight - 0.6, 1e-9));

    final a = newGame()..setMove(1, 0);
    final b = newGame()..setMove(1, 1);
    final startY = b.py;
    a.update(0.5);
    b.update(0.5);
    expect(a.px - escapeWidth / 2, closeTo(escapePlayerSpeed * 0.5, 1e-6));
    expect(
      b.px - escapeWidth / 2,
      closeTo(escapePlayerSpeed * 0.5 * sqrt1_2, 1e-6),
    );
    expect(b.py - startY, closeTo(escapePlayerSpeed * 0.5 * sqrt1_2, 1e-6));
  });

  test('fruit is thrown only while held, at a steady rate, three at most', () {
    final game = newGame();
    expect(game.update(1).where((e) => e == EscapeEvent.thrown), isEmpty);
    game.firing = true;
    var thrown = 0;
    for (var i = 0; i < 70; i++) {
      thrown += game.update(0.01).where((e) => e == EscapeEvent.thrown).length;
    }
    // At 0, 0.3 and 0.6 seconds; then three are in the air.
    expect(thrown, 3);
    expect(game.shots, hasLength(3));
    run(game, 0.5);
    expect(game.shots.length, lessThanOrEqualTo(escapeMaxShots));
    // Once the first has gone off the top, another goes.
    thrown += run(game, 1).where((e) => e == EscapeEvent.thrown).length;
    expect(thrown, greaterThan(3));
    game.firing = false;
    run(game, 3);
    expect(game.shots, isEmpty);
  });

  test('each animal needs its fruit and pays its points', () {
    for (final (beast, fruit, points) in [
      (Beast.hyena, 1, 100),
      (Beast.gull, 1, 50),
      (Beast.lion, 2, 100),
      (Beast.pelican, 2, 150),
      (Beast.croc, 3, 150),
    ]) {
      final game = inWaves();
      final e = still(game, beast, 5, 3);
      final events = <EscapeEvent>[];
      game.px = 5;
      game.firing = true;
      for (var i = 0; i < 600 && e.mode != EnemyMode.leaving; i++) {
        e.age = 0;
        events.addAll(game.update(1 / 60));
      }
      expect(game.score, points, reason: '$beast');
      expect(events.where((v) => v == EscapeEvent.full), hasLength(1));
      expect(e.full, isTrue);
      expect(e.hp, 0);
      expect(beastFruit[beast], fruit);
      expect(beastPoints[beast], points);
    }
    expect(bossPoints, 1000);
  });

  test('a full animal turns round and leaves, and can no longer be hit', () {
    final game = inWaves();
    final e = still(game, Beast.hyena, 3, 4);
    expect(throwsToFill(game, e), greaterThanOrEqualTo(1));
    expect(e.mode, EnemyMode.leaving);
    expect(e.hittable, isFalse);
    final before = game.score;
    run(game, 4);
    expect(game.enemies.contains(e), isFalse, reason: 'it left the screen');
    expect(game.score, before);
    expect(game.hearts, escapeHearts, reason: 'a leaving animal never bites');
  });

  test('a bite costs a heart and a moment of blinking', () {
    final game = inWaves();
    expect(game.hearts, 3);
    final e = still(game, Beast.lion, game.px, game.py);
    e.age = 1;
    final events = game.update(1 / 60);
    expect(events, contains(EscapeEvent.ouch));
    expect(game.hearts, 2);
    expect(game.invulnerable, greaterThan(1.4));
    // Still on top of Chigüi, but it cannot hurt while blinking.
    void stayOnTop(double seconds) {
      for (var t = 0.0; t < seconds; t += 1 / 60) {
        e
          ..x = game.px
          ..y = game.py
          ..age = 1;
        game.update(1 / 60);
      }
    }

    stayOnTop(1);
    expect(game.hearts, 2);
    stayOnTop(0.7);
    expect(game.hearts, 1, reason: 'blinking is over: bitten again');
  });

  test('a fish costs a heart too, and is used up', () {
    final game = inWaves();
    game.hazards.add(
      Hazard(
        HazardKind.fish,
        x: game.px,
        y: game.py,
        w: 0.6,
        h: 0.6,
        life: 5,
        round: true,
      ),
    );
    final events = game.update(1 / 60);
    expect(events, contains(EscapeEvent.ouch));
    expect(game.hearts, 2);
    expect(game.hazards.where((h) => h.kind == HazardKind.fish), isEmpty);
  });

  test('warnings never hurt', () {
    final game = inWaves();
    game.hazards.add(
      Hazard(
        HazardKind.warnColumn,
        x: game.px,
        y: game.py,
        w: 3,
        h: 3,
        life: 5,
      ),
    );
    run(game, 1);
    expect(game.hearts, 3);
  });

  test('the last heart ends the run, and a new run starts in the zoo', () {
    final game = inWaves();
    game.hearts = 1;
    game.stage = 2;
    final e = still(game, Beast.croc, game.px, game.py)..age = 1;
    final events = game.update(1 / 60);
    expect(events, containsAll([EscapeEvent.ouch, EscapeEvent.gameOver]));
    expect(game.over, isTrue);
    expect(game.finished, isTrue);
    expect(game.update(5), isEmpty);
    expect(e.age, lessThan(1.1), reason: 'nothing moves any more');

    final next = newGame();
    expect(next.stage, 0);
    expect(next.phase, EscapePhase.intro);
    expect(next.hearts, escapeHearts);
  });

  test('a stage lasts three minutes: waves go on until the minimum time', () {
    final game = newGame();
    var bossAt = 0.0;
    var elapsed = 0.0;
    while (game.stage == 0 && elapsed < 900) {
      bot(game);
      game.update(1 / 30);
      elapsed += 1 / 30;
      if (game.boss != null && bossAt == 0) bossAt = elapsed;
    }
    expect(game.stage, 1, reason: 'the bot beat the boss');
    expect(
      bossAt,
      greaterThanOrEqualTo(escapeStageIntro + escapeMinWaveSeconds),
    );
    expect(elapsed, greaterThanOrEqualTo(180));
    expect(game.score, greaterThan(bossPoints));
  });

  test('waves also wait for the minimum number of animals', () {
    final game = inWaves();
    game.stageTime = escapeMinWaveSeconds + 1;
    game.resolved = escapeMinEnemies - 1;
    game.hearts = 1000;
    run(game, 3);
    expect(game.boss, isNull);
    expect(game.enemies, isNotEmpty);
    game.enemies.clear();
    game.resolved = escapeMinEnemies;
    run(game, escapeWaveGap + 0.5);
    expect(game.boss, isNotNull);
  });

  test('a boss needs more fruit than can hit in 45 seconds', () {
    for (var stage = 0; stage < 4; stage++) {
      expect(
        escapeBossHp(stage),
        greaterThanOrEqualTo(escapeBossMinSeconds * escapeMaxHitRate),
      );
    }
    expect(escapeBossHp(3), greaterThan(escapeBossHp(0)));
    expect(escapeBossHp(1, legend: true), greaterThan(escapeBossHp(1) * 1.4));

    // Perfect aim at full rate: the fight takes at least that long.
    for (var stage = 0; stage < 4; stage++) {
      final game = inWaves(stage: stage);
      game.stageTime = escapeMinWaveSeconds;
      game.resolved = escapeMinEnemies;
      game.hearts = 100000;
      while (game.boss == null) {
        game.update(1 / 30);
      }
      game.py = escapeTop;
      game.firing = true;
      var fight = 0.0;
      while (game.phase == EscapePhase.boss && fight < 600) {
        game.px = game.boss!.x;
        game.update(1 / 60);
        fight += 1 / 60;
      }
      expect(game.phase, EscapePhase.bossLeaves, reason: 'stage $stage');
      expect(
        fight - escapeBossEntrance,
        greaterThanOrEqualTo(escapeBossMinSeconds),
        reason: 'stage $stage',
      );
    }
  });

  test('a boss never repeats an attack and always warns first', () {
    for (var stage = 0; stage < 4; stage++) {
      final game = inWaves(stage: stage);
      game.stageTime = escapeMinWaveSeconds;
      game.resolved = escapeMinEnemies;
      game.hearts = 100000;
      while (game.boss == null) {
        game.update(1 / 30);
      }
      final boss = game.boss!;
      final seen = <BossAttack>[];
      BossAttack? last;
      for (var i = 0; i < 90 * 60 && seen.length < 10; i++) {
        final before = Set.of(game.hazards);
        game.update(1 / 60);
        final attack = boss.attack;
        if (attack != null && attack != last) {
          // The moment an attack starts: the warning has its time left, and
          // nothing that hurts exists yet.
          expect(boss.telegraph, greaterThan(escapeTelegraph - 0.05));
          for (final h in game.hazards.where((h) => !before.contains(h))) {
            expect(
              h.warning || h.delay >= escapeTelegraph - 0.05,
              isTrue,
              reason: '$attack: ${h.kind} would hurt before the warning ends',
            );
          }
          if (seen.isNotEmpty) expect(attack, isNot(seen.last));
          seen.add(attack);
          expect(bossAttacks[boss.beast], contains(attack));
        }
        last = attack;
      }
      expect(seen.length, greaterThanOrEqualTo(8), reason: 'stage $stage');
      expect(seen.toSet(), hasLength(3), reason: 'all three attacks used');
    }
  });

  /// Waits for the first boss of [stage] and its entrance to be over.
  EscapeGame bossReady(int stage) {
    final game = inWaves(stage: stage);
    game.stageTime = escapeMinWaveSeconds;
    game.resolved = escapeMinEnemies;
    game.hearts = 100000;
    while (game.boss == null) {
      game.update(1 / 30);
    }
    run(game, escapeBossEntrance + 0.1);
    return game;
  }

  test('the hyena pack puts every hyena on the field', () {
    for (var seed = 1; seed < 6; seed++) {
      final game = bossReady(1);
      final boss = game.boss!;
      var found = false;
      for (var i = 0; i < 120 * 60 && !found; i++) {
        game.update(1 / 60);
        if (boss.attack == BossAttack.pack) {
          final packs = game.hazards.where((h) => h.kind == HazardKind.pack);
          expect(packs.length, 4 + boss.phase, reason: 'seed $seed');
          found = true;
        }
      }
      expect(found, isTrue);
      // They are still all there while they wait to come in.
      game.update(0.2);
      expect(
        game.hazards.where((h) => h.kind == HazardKind.pack).length,
        greaterThanOrEqualTo(4),
      );
    }
  });

  test('the boss sways smoothly through its speed-ups', () {
    final game = bossReady(0);
    final boss = game.boss!;
    var last = boss.x;
    var maxStep = 0.0;
    final phases = <int>{};
    while (boss.hp > 0 && game.phase == EscapePhase.boss) {
      boss.hp = max(0, boss.hp - 1);
      if (boss.hp == 0) break;
      game.update(1 / 60);
      maxStep = max(maxStep, (boss.x - last).abs());
      last = boss.x;
      phases.add(boss.phase);
    }
    expect(phases, {0, 1, 2});
    expect(maxStep, lessThan(0.05), reason: 'no jump when the rate changes');
  });

  test(
    'reinforcements come in on the field, even from the boss at the edge',
    () {
      final game = bossReady(0);
      final boss = game.boss!;
      boss.sway = pi / 2;
      for (var i = 0; i < 200 * 60; i++) {
        game.update(1 / 60);
        for (final e in game.enemies) {
          if (e.mode == EnemyMode.diving) {
            expect(e.startX, inInclusiveRange(0.8, escapeWidth - 0.8));
          }
        }
        if (boss.attack == BossAttack.reinforcements) break;
      }
    },
  );

  test('a boss speeds up at two thirds and one third of its fruit', () {
    final boss = Boss(Beast.lion, 100);
    expect([boss.phase, boss.rate], [0, 1.0]);
    boss.hp = 66;
    expect(boss.phase, 1);
    boss.hp = 33;
    expect(boss.phase, 2);
    expect(boss.rate, greaterThan(1.3));
  });

  test('golden aim: most of the fruit in a boss fight on target', () {
    EscapeGame fight({required bool aim}) {
      final game = inWaves();
      game.stageTime = escapeMinWaveSeconds;
      game.resolved = escapeMinEnemies;
      game.hearts = 100000;
      while (game.boss == null) {
        game.update(1 / 30);
      }
      game.firing = true;
      while (game.phase == EscapePhase.boss) {
        game.px = aim ? game.boss!.x : 0.55;
        game.update(1 / 60);
      }
      return game;
    }

    final good = fight(aim: true);
    expect(good.lastAccuracy, greaterThanOrEqualTo(escapeGoldenAim));
    expect(good.goldenAim, isTrue);
    final bad = fight(aim: false);
    expect(bad.lastAccuracy, lessThan(escapeGoldenAim));
    expect(bad.goldenAim, isFalse);
  });

  test('beating the last boss brings Chigüi home', () {
    final game = inWaves(stage: 3);
    game.stageTime = escapeMinWaveSeconds;
    game.resolved = escapeMinEnemies;
    game.hearts = 100000;
    final events = <EscapeEvent>[];
    for (var i = 0; i < 900 * 30 && !game.won; i++) {
      bot(game);
      events.addAll(game.update(1 / 30));
    }
    expect(game.won, isTrue);
    expect(game.finished, isTrue);
    expect(events, containsAll([EscapeEvent.bossFull, EscapeEvent.home]));
    expect(game.furthest, 3);
  });

  test('beating a boss moves on to the next stage with a banner', () {
    final game = inWaves(stage: 1);
    game.stageTime = escapeMinWaveSeconds;
    game.resolved = escapeMinEnemies;
    final events = <EscapeEvent>[];
    while (game.stage == 1) {
      bot(game);
      events.addAll(game.update(1 / 30));
    }
    expect(game.stage, 2);
    expect(game.furthest, 2);
    expect(game.phase, EscapePhase.intro);
    expect(game.previousStage, 1);
    expect(game.scroll, lessThan(1));
    expect(events, contains(EscapeEvent.stageClear));
    run(game, escapeScrollSeconds + 0.2);
    expect(game.scroll, 1);
  });

  test('later stages, laps and Legend are harder', () {
    expect(inWaves(stage: 3).pace, greaterThan(inWaves().pace));
    final lap2 = newGame(lap: 1);
    expect(lap2.pace, closeTo(1 + escapeLapPace, 1e-9));
    expect(
      newGame(lap: 50).pace,
      closeTo(1 + escapeLapPace * escapeMaxLaps, 1e-9),
      reason: 'laps stop counting at a cap',
    );
    final legend = newGame(legend: true);
    expect(legend.pace, closeTo(escapeLegendPace, 1e-9));
    expect(legend.hearts, escapeLegendHearts);
    expect(newGame().hearts, escapeHearts);

    // Shorter blinking on Legend.
    final game = inWaves(legend: true);
    still(game, Beast.lion, game.px, game.py).age = 1;
    game.update(1 / 60);
    expect(game.invulnerable, lessThan(escapeInvulnerable));
    expect(game.over, isTrue, reason: 'one heart only');
  });

  test('a run starting at a later stage begins with no points', () {
    final game = newGame(startStage: 2);
    expect(game.stage, 2);
    expect(game.furthest, 2);
    expect(game.score, 0);
    expect(game.stageKind, Stage.pond);
  });

  test('birds spit fish at Chigüi', () {
    final game = inWaves(stage: 2);
    game.hearts = 1000;
    game.enemies.add(
      Enemy(Beast.gull, x: 5, y: 2)
        ..mode = EnemyMode.flying
        ..dir = 1
        ..shotIn = 0.1,
    );
    final events = run(game, 1);
    expect(events, contains(EscapeEvent.spit));
    expect(game.hazards.any((h) => h.kind == HazardKind.fish), isTrue);
  });

  test('divers break off the formation and bite', () {
    final game = inWaves();
    game.hearts = 1000;
    run(game, 14);
    expect(
      game.enemies.any((e) => e.mode == EnemyMode.diving) || game.resolved > 0,
      isTrue,
    );
  });
}
