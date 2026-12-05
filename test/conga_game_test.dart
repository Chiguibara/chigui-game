import 'dart:math';

import 'package:chigui_game/game/rules.dart';
import 'package:chigui_game/minigame/catch_game.dart';
import 'package:chigui_game/minigame/conga_game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CongaGame newGame({int cols = 12, int rows = 18, int seed = 1}) =>
      CongaGame(cols: cols, rows: rows, random: Random(seed))..start();

  /// Turns ([side] 0 goes straight), puts the fruit right ahead of Chigüi
  /// and steps onto it.
  List<CongaEvent> eat(CongaGame game, [int side = 0]) {
    final heading = game.heading.turned(side);
    final next = (
      (game.line.first.$1 + heading.dx + game.cols) % game.cols,
      (game.line.first.$2 + heading.dy + game.rows) % game.rows,
    );
    if (side != 0) game.turn(side);
    game.stones.remove(next);
    game.fruit = next;
    return game.step();
  }

  /// Puts a stone right ahead of Chigüi and steps into it.
  List<CongaEvent> hitStone(CongaGame game) {
    game.stones.add((
      (game.line.first.$1 + game.heading.dx + game.cols) % game.cols,
      (game.line.first.$2 + game.heading.dy + game.rows) % game.rows,
    ));
    return game.step();
  }

  test('Chigüi starts alone with a fruit nearby, and waits for the tap', () {
    final game = CongaGame(cols: 12, rows: 18, random: Random(1));
    final head = game.line.single;
    expect(game.length, 1);
    expect((game.fruit.$1 - head.$1).abs() <= 3, isTrue);
    expect(game.update(10), isEmpty);
    expect(game.line.single, head);
    game.start();
    game.update(1);
    expect(game.line.single, isNot(head));
  });

  test('edges wrap on both axes', () {
    final game = newGame(cols: 4, rows: 4);
    game.line[0] = (3, 2);
    game.step();
    expect(game.line.first, (0, 2));
    game.turn(-1);
    game.step();
    game.step();
    game.step();
    expect(game.line.first, (0, 3), reason: 'up from row 2 wraps to row 3');
  });

  test('turns are relative to where Chigüi faces', () {
    final game = newGame();
    expect(game.heading, Heading.right);
    game.turn(1);
    game.step();
    expect(game.heading, Heading.down);
    game.turn(1);
    game.step();
    expect(game.heading, Heading.left);
    game.turn(-1);
    game.step();
    expect(game.heading, Heading.down);
  });

  test('taps queue: two quick turns make a U-turn on consecutive steps', () {
    final game = newGame();
    game.turn(1);
    game.turn(1);
    game.turn(1);
    game.step();
    expect(game.heading, Heading.down);
    game.step();
    expect(game.heading, Heading.left);
    game.step();
    expect(game.heading, Heading.left, reason: 'a third tap was not queued');
  });

  test('eating grows the line and puts the next fruit on a free cell', () {
    final game = newGame(cols: 40, rows: 40);
    for (var i = 1; i <= 30; i++) {
      final events = eat(game, i % 9 == 0 ? 1 : 0);
      expect(events, contains(CongaEvent.ate));
      expect(game.length, i + 1);
      expect(game.fruitEaten, i);
      expect(game.line, isNot(contains(game.fruit)));
      expect(game.stones, isNot(contains(game.fruit)));
      expect(fruitKinds, contains(game.fruitKind));
    }
  });

  test('a stone comes every five fruits, never near the line or ahead', () {
    final game = newGame(cols: 40, rows: 40);
    for (var i = 1; i <= 20; i++) {
      final before = game.stones.length;
      eat(game);
      if (i % congaStoneEvery != 0) {
        expect(game.stones, hasLength(before));
        continue;
      }
      expect(game.stones, hasLength(before + 1));
      final stone = game.stones.last;
      expect(game.line, isNot(contains(stone)));
      expect(stone, isNot(game.fruit));
      for (var k = 1; k <= congaStoneFreeAhead; k++) {
        expect(
          stone,
          isNot((
            (game.line.first.$1 + game.heading.dx * k) % game.cols,
            (game.line.first.$2 + game.heading.dy * k) % game.rows,
          )),
        );
      }
    }
  });

  test('never more than eight stones on the board', () {
    final game = newGame(cols: 40, rows: 40);
    for (var i = 0; i < congaMaxStones; i++) {
      game.stones.add((i, 0));
    }
    for (var i = 0; i < 10; i++) {
      eat(game);
    }
    expect(game.stones, hasLength(congaMaxStones));
  });

  test('the board follows the screen with about the same cells', () {
    for (final (w, h) in [
      (360.0, 640.0),
      (1920.0, 1000.0),
      (800.0, 800.0),
      (1366.0, 600.0),
    ]) {
      final (cols, rows) = congaBoardFor(w, h);
      expect(cols * rows, closeTo(congaCells, congaCells * 0.1));
      expect((w / cols) / (h / rows), closeTo(1, 0.2), reason: '$w x $h');
    }
    final (cols, rows) = congaBoardFor(360, 640);
    expect(rows, greaterThan(cols));
  });

  test('a step remembers where the line was, for the screen to slide', () {
    final game = newGame(cols: 40, rows: 40);
    eat(game);
    final before = List.of(game.line);
    game.step();
    expect(game.previous, before);
    expect(game.line.first, isNot(before.first));
    // Growing: the new follower appears where the tail was.
    final tail = game.line.last;
    eat(game);
    expect(game.previous, hasLength(game.length));
    expect(game.previous.last, tail);
    expect(game.line.last, tail);
    expect(game.eaten, game.line.first);
  });

  test('speed rises with each fruit up to a cap', () {
    final game = newGame(cols: 80, rows: 4);
    expect(game.speed, congaSpeedStart);
    eat(game);
    expect(game.speed, greaterThan(congaSpeedStart));
    for (var i = 0; i < 70; i++) {
      eat(game);
    }
    expect(game.speed, congaSpeedCap);
  });

  test('a stone stops the line, loses the last three and uses a heart', () {
    final game = newGame(cols: 40, rows: 40);
    for (var i = 0; i < 5; i++) {
      eat(game);
    }
    game.stones.clear();
    final head = game.line.first;
    final cells = [...game.line];
    expect(game.length, 6);
    expect(hitStone(game), [CongaEvent.bump]);
    expect(game.line.first, head, reason: 'Chigüi stays put');
    expect(game.length, 6 - congaRunaways);
    expect(game.runaways.map((r) => r.cell), cells.sublist(3));
    expect(game.stones, isEmpty, reason: 'the stone rolled away');
    expect(game.hearts, congaHearts - 1);
    expect(game.over, isFalse);
    expect(game.paused, isTrue);

    // Stands still for the bump, then goes on.
    game.update(congaBumpPause.inMilliseconds / 1000 - 0.1);
    expect(game.line.first, head);
    game.update(0.5);
    expect(game.paused, isFalse);
    expect(game.runaways, isEmpty);
    game.update(0.5);
    expect(game.line.first, isNot(head));
  });

  test('biting the line sends the capybaras from the bite to the end away', () {
    final game = newGame();
    game.line
      ..clear()
      ..addAll([(2, 2), (2, 3), (3, 3), (3, 2), (3, 1)]);
    game.heading = Heading.right;
    expect(game.step(), [CongaEvent.bump]);
    expect(game.line, [(2, 2), (2, 3), (3, 3)]);
    expect(game.runaways.map((r) => r.cell), [(3, 2), (3, 1)]);
    expect(game.hearts, congaHearts - 1);
  });

  test('moving into the tail is not a bite, as the tail moves away', () {
    final game = newGame();
    game.line
      ..clear()
      ..addAll([(2, 2), (2, 3), (3, 3), (3, 2)]);
    game.heading = Heading.right;
    expect(game.step(), isEmpty);
    expect(game.line, [(3, 2), (2, 2), (2, 3), (3, 3)]);
    expect(game.hearts, congaHearts);
  });

  test('the third bump ends the round, and bumps never cost more', () {
    final game = newGame();
    expect(hitStone(game), [CongaEvent.bump]);
    expect(hitStone(game), [CongaEvent.bump]);
    expect(game.over, isFalse);
    expect(hitStone(game), [CongaEvent.bump, CongaEvent.fedUp]);
    expect(game.over, isTrue);
    expect(game.full, isFalse);
    expect(game.hearts, 0);
    expect(game.update(5), isEmpty);
  });

  test('the record is the longest line at any moment', () {
    final game = newGame(cols: 40, rows: 40);
    expect(game.longest, 1);
    for (var i = 0; i < 6; i++) {
      eat(game);
    }
    expect(game.longest, 7);
    hitStone(game);
    expect(game.length, 4);
    expect(game.longest, 7);
  });

  test('coins count fruit, one per five, at most five a round', () {
    expect(coinsForConga(0), 0);
    expect(coinsForConga(4), 0);
    expect(coinsForConga(5), 1);
    expect(coinsForConga(24), 4);
    expect(coinsForConga(25), 5);
    expect(coinsForConga(400), congaMaxCoinsPerRound);
  });

  test('a full board ends the round', () {
    final game = newGame(cols: 2, rows: 2);
    expect(game.line.single, (1, 1));
    expect(eat(game), [CongaEvent.ate]);
    expect(eat(game, 1), [CongaEvent.ate]);
    expect(eat(game, 1), [CongaEvent.ate, CongaEvent.full]);
    expect(game.length, 4);
    expect(game.over, isTrue);
    expect(game.full, isTrue);
  });
}
