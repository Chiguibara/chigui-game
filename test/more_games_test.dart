import 'dart:async';
import 'dart:math';

import 'package:chigui_game/data/json_game_repository.dart';
import 'package:chigui_game/game/achievements.dart';
import 'package:chigui_game/game/pet_controller.dart';
import 'package:chigui_game/game/pet_state.dart';
import 'package:chigui_game/game/rules.dart'
    show coinsForSpots, maxMinigameCoinsPerDay;
import 'package:chigui_game/l10n/app_localizations.dart';
import 'package:chigui_game/minigame/bath_game.dart';
import 'package:chigui_game/minigame/conga_game.dart';
import 'package:chigui_game/minigame/conga_screen.dart';
import 'package:chigui_game/minigame/bath_screen.dart';
import 'package:chigui_game/minigame/game_parts.dart'
    show gamesAnnouncementOwed;
import 'package:chigui_game/minigame/games_screen.dart';
import 'package:chigui_game/minigame/hide_game.dart';
import 'package:chigui_game/minigame/hide_screen.dart';
import 'package:chigui_game/minigame/math_game.dart';
import 'package:chigui_game/minigame/math_screen.dart';
import 'package:chigui_game/minigame/memory_game.dart';
import 'package:chigui_game/minigame/memory_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // An announcement left owed by one test must not show in the next.
  setUp(() => gamesAnnouncementOwed = false);

  Future<PetController> controller() async {
    SharedPreferences.setMockInitialValues({});
    return PetController.load(
      await JsonGameRepository.open(),
      clock: () => DateTime(2026, 10, 12, 16),
    );
  }

  final lookupEn = lookupAppLocalizations(const Locale('en'));

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1080, 2340);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen,
      ),
    );
  }

  /// Pumps frames for [duration], as a screen would, so chained animations
  /// run on time.
  Future<void> frames(WidgetTester tester, Duration duration) async {
    const frame = Duration(milliseconds: 50);
    for (var t = Duration.zero; t < duration; t += frame) {
      await tester.pump(frame);
    }
  }

  testWidgets('the game list opens each game', (tester) async {
    await show(tester, GamesScreen(controller: await controller()));
    for (final (game, hint) in [
      ('Fruit memory', 'Turn over two cards'),
      ('Hide and seek', 'Chigüi hides under a box'),
      ('Fruit catch', 'Drag to move Chigüi'),
      ('Bath time', 'Pop Chigüi into the tub'),
      ('Maths class', 'Chigüi brought maths homework'),
    ]) {
      await tester.tap(find.text(game));
      await tester.pumpAndSettle();
      expect(find.textContaining(hint), findsOneWidget);
      await tester.ensureVisible(find.text('Other games'));
      await tester.tap(find.text('Other games'));
      await tester.pumpAndSettle();
    }
    expect(find.text('What shall we play?'), findsOneWidget);
  });

  testWidgets('memory: finding every pair pays a coin per two pairs', (
    tester,
  ) async {
    final pet = await controller();
    await show(tester, MemoryScreen(controller: pet, random: Random(5)));
    final cards = MemoryGame(pairs: 3, random: Random(5)).cards;

    await tester.tap(find.text('6 cards'));
    await tester.pump();

    // A miss first: the cards turn back and nothing is lost.
    final miss = [
      for (var i = 1; i < 6; i++)
        if (cards[i] != cards[0]) i,
    ];
    await tester.tap(find.byKey(const ValueKey('card-0')));
    await tester.tap(find.byKey(ValueKey('card-${miss.first}')));
    await tester.pump(memoryMissShown + const Duration(milliseconds: 300));

    final done = <int>{};
    for (var i = 0; i < 6; i++) {
      if (done.contains(i)) continue;
      final j = [
        for (var k = i + 1; k < 6; k++)
          if (cards[k] == cards[i]) k,
      ];
      done.addAll([i, j.single]);
      await tester.tap(find.byKey(ValueKey('card-$i')));
      await tester.tap(find.byKey(ValueKey('card-${j.single}')));
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Great game!'), findsOneWidget);
    expect(find.text('3 pairs found'), findsOneWidget);
    expect(pet.state.coins, 1, reason: 'one coin per two pairs');
    expect(pet.state.level(Need.fun), greaterThan(PetState.initialLevel));
  });

  testWidgets('maths: ten questions, coins by level and first tries', (
    tester,
  ) async {
    final pet = await controller();
    await show(tester, MathScreen(controller: pet, random: Random(4)));
    // The same random questions as the screen's round.
    final round = MathRound(MathLevel.equations, random: Random(4));

    await tester.tap(find.text('Equations and %'));
    await tester.pump();
    for (var q = 0; q < mathQuestions; q++) {
      final problem = round.problem;
      expect(find.textContaining(mathText(problem, lookupEn)), findsOneWidget);
      // Wrong first on the first five questions: it costs nothing.
      if (q < 5) {
        final wrong = problem.options.firstWhere((o) => o != problem.answer);
        await tester.tap(find.byKey(ValueKey('answer-$wrong')));
        await tester.pump();
        expect(find.text('Almost! Try another one.'), findsOneWidget);
        round.pick(wrong);
      }
      await tester.tap(find.byKey(ValueKey('answer-${problem.answer}')));
      round.pick(problem.answer);
      round.next();
      await frames(tester, const Duration(seconds: 1));
    }
    expect(find.text('Great game!'), findsOneWidget);
    expect(find.text('5 of 10 right first time!'), findsOneWidget);
    expect(pet.state.coins, 2, reason: 'half the top level\'s 4 coins');
  });

  testWidgets('maths: a flawless round earns the maths whiz, once', (
    tester,
  ) async {
    final pet = await controller();
    Future<void> perfectRound(int seed) async {
      await show(tester, MathScreen(controller: pet, random: Random(seed)));
      final round = MathRound(MathLevel.sums, random: Random(seed));
      await tester.tap(find.text('Sums to 10'));
      await tester.pump();
      for (var q = 0; q < mathQuestions; q++) {
        final answer = round.problem.answer;
        await tester.tap(find.byKey(ValueKey('answer-$answer')));
        round.pick(answer);
        round.next();
        await frames(tester, const Duration(seconds: 1));
      }
    }

    await perfectRound(1);
    expect(find.text('10 of 10 right first time!'), findsOneWidget);
    expect(find.text('New achievement! Maths whiz'), findsOneWidget);
    expect(pet.state.achievements, {Achievement.mathWhiz});

    // Already earned: no announcement the second time.
    await tester.pumpWidget(const SizedBox());
    await perfectRound(2);
    expect(find.text('10 of 10 right first time!'), findsOneWidget);
    expect(find.textContaining('New achievement!'), findsNothing);
  });

  testWidgets('hide and seek: five turns, a coin per find', (
    tester,
  ) async {
    final pet = await controller();
    await show(tester, HideScreen(controller: pet, random: Random(7)));
    // The same random choices as the screen's game.
    final game = HideGame(random: Random(7));

    await tester.tap(find.text('Start'));
    for (var turn = 0; turn < hideTurns; turn++) {
      game.startTurn();
      game.swaps.forEach(game.swap);
      while (find.text('Where is Chigüi?').evaluate().isEmpty) {
        await frames(tester, const Duration(milliseconds: 100));
      }
      // Right on even turns, wrong on odd ones.
      final box = turn.isEven
          ? game.chiguiBox
          : (game.chiguiBox + 1) % hideBoxes;
      await tester.tap(find.byKey(ValueKey('box-$box')));
      await frames(tester, const Duration(milliseconds: 900));
      expect(
        find.text(turn.isEven ? 'You found me!' : 'Peekaboo! I was over here!'),
        findsOneWidget,
      );
      game.guess(box);
      await frames(tester, const Duration(seconds: 2));
    }
    expect(find.text('Great game!'), findsOneWidget);
    expect(find.text('You found Chigüi 3 times'), findsOneWidget);
    expect(pet.state.coins, 3);
  });

  testWidgets('hide and seek: after a long time without a find, '
      "Chigüi's box trembles", (tester) async {
    final pet = await controller();
    await show(tester, HideScreen(controller: pet, random: Random(7)));
    final game = HideGame(random: Random(7))..startTurn();
    game.swaps.forEach(game.swap);

    await tester.tap(find.text('Start'));
    while (find.text('Where is Chigüi?').evaluate().isEmpty) {
      await frames(tester, const Duration(milliseconds: 100));
    }
    double angle(int box) => tester
        .widget<Transform>(
          find.descendant(
            of: find.byKey(ValueKey('box-$box')),
            matching: find.byType(Transform),
          ),
        )
        .transform
        .getRotation()
        .entry(1, 0);

    await frames(tester, const Duration(seconds: 1));
    expect(angle(game.chiguiBox), 0);

    await tester.pump(hideHintAfter);
    await frames(tester, const Duration(milliseconds: 150));
    expect(angle(game.chiguiBox), isNot(0));
    expect(angle((game.chiguiBox + 1) % hideBoxes), 0);

    // Picking stops the trembling.
    await tester.tap(find.byKey(ValueKey('box-${game.chiguiBox}')));
    await frames(tester, const Duration(milliseconds: 100));
    expect(angle(game.chiguiBox), 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('bath time: in the tub, cleaned tool by tool, coins at the end', (
    tester,
  ) async {
    final pet = await controller();
    await show(tester, BathScreen(controller: pet, random: Random(7)));
    // The same random spots as the screen's game.
    final game = BathGame(random: Random(7));

    await tester.tap(find.text('Start'));
    await frames(tester, const Duration(seconds: 2));
    expect(find.text('Tap Chigüi to hop into the tub!'), findsOneWidget);
    await tester.tapAt(
      tester.getRect(find.byKey(const ValueKey('bath-chigui'))).center,
    );
    await frames(tester, const Duration(seconds: 1));
    expect(find.text('Pick something and clean the sticky spots'), findsOne);

    Future<void> use(BathTool tool, double x, double y) async {
      await tester.tap(find.byKey(ValueKey('tool-${tool.name}')));
      final chigui = tester.getRect(find.byKey(const ValueKey('bath-chigui')));
      await tester.tapAt(chigui.topLeft + Offset(x, y) * chigui.width);
      await frames(tester, const Duration(milliseconds: 100));
    }

    game.hopIn();
    while (game.stage == BathStage.wash) {
      final spot = game.spots.firstWhere((s) => s.needs != null);
      final tool = spot.needs!;
      game.use(tool, spot.x, spot.y);
      await use(tool, spot.x, spot.y);
    }
    expect(
      find.text('Squeaky clean! Toss some yuzus into the water'),
      findsOne,
    );
    for (var i = 0; i < bathYuzus; i++) {
      await use(BathTool.yuzu, 0.5, 0.5);
    }
    await frames(tester, const Duration(seconds: 4));
    expect(find.text('Out of the water! Dry Chigüi with the towel'), findsOne);
    await tester.tap(find.byKey(const ValueKey('tool-towel')));
    final chigui = tester.getRect(find.byKey(const ValueKey('bath-chigui')));
    for (var i = 0; i < 10; i++) {
      await tester.dragFrom(chigui.center, Offset(chigui.width * 0.3, 0));
      await frames(tester, const Duration(milliseconds: 100));
    }
    await frames(tester, const Duration(seconds: 2));
    expect(find.text('Great game!'), findsOneWidget);
    expect(pet.state.coins, coinsForSpots(game.spots.length));
  });

  testWidgets('bath time: a wrong tool does nothing but hint', (tester) async {
    final pet = await controller();
    await show(tester, BathScreen(controller: pet, random: Random(7)));
    await tester.tap(find.text('Start'));
    await frames(tester, const Duration(seconds: 2));
    await tester.tapAt(
      tester.getRect(find.byKey(const ValueKey('bath-chigui'))).center,
    );
    await frames(tester, const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('tool-towel')));
    final chigui = tester.getRect(find.byKey(const ValueKey('bath-chigui')));
    await tester.tapAt(chigui.center);
    await frames(tester, const Duration(milliseconds: 300));
    expect(find.text('Pick something and clean the sticky spots'), findsOne);
    expect(pet.state.coins, 0);
    await tester.pumpWidget(const SizedBox());
  });

  group('conga', () {
    testWidgets('the card is locked until a minigame medal', (tester) async {
      final pet = await controller();
      await show(tester, GamesScreen(controller: pet));
      await tester.ensureVisible(find.text("Chigüi's conga"));
      expect(
        find.text('Earn a medal in any game to unlock it'),
        findsNWidgets(2),
        reason: 'the conga and the Capyscape wait together',
      );
      await tester.tap(find.text("Chigüi's conga"));
      await tester.pumpAndSettle();
      expect(find.text('What shall we play?'), findsOneWidget);
      await tester.ensureVisible(find.text('The Great Capyscape'));
      await tester.tap(find.text('The Great Capyscape'));
      await tester.pumpAndSettle();
      expect(find.text('What shall we play?'), findsOneWidget);

      // The collector medal is not from a minigame.
      pet.finishRound(0, achievement: Achievement.collector);
      await show(tester, GamesScreen(controller: pet));
      expect(
        find.text('Earn a medal in any game to unlock it'),
        findsNWidgets(2),
      );

      pet.finishRound(0, achievement: Achievement.fruitMuncher);
      await show(tester, GamesScreen(controller: pet));
      expect(find.text('Earn a medal in any game to unlock it'), findsNothing);
      await tester.ensureVisible(find.text("Chigüi's conga"));
      await tester.tap(find.text("Chigüi's conga"));
      await tester.pumpAndSettle();
      expect(find.textContaining('Turn Chigüi with the arrows'), findsOne);
      await tester.tap(find.text('Other games'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('The Great Capyscape'));
      await tester.tap(find.text('The Great Capyscape'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ended up in the zoo'), findsOne);
    });

    testWidgets('the first minigame medal announces the new games, once', (
      tester,
    ) async {
      final pet = await controller();
      // Answers each sum on screen, right the first time.
      Future<void> perfectMathRound() async {
        final sum = RegExp(r'^(\d+) ([+\-\u2212\u00d7]) (\d+)');
        for (var q = 0; q < mathQuestions; q++) {
          final text = tester
              .widgetList<Text>(find.byType(Text))
              .map((t) => t.data ?? '')
              .firstWhere(sum.hasMatch);
          final m = sum.firstMatch(text)!;
          final x = int.parse(m[1]!);
          final y = int.parse(m[3]!);
          final answer = switch (m[2]) {
            '+' => x + y,
            '\u00d7' => x * y,
            _ => x - y,
          };
          await tester.tap(find.byKey(ValueKey('answer-$answer')));
          await frames(tester, const Duration(seconds: 1));
        }
        await frames(tester, const Duration(milliseconds: 500));
      }

      // Through the list of games, which shows both new cards afterwards.
      await show(tester, GamesScreen(controller: pet));
      await tester.tap(find.text('Maths class'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sums to 10'));
      await tester.pump();
      await perfectMathRound();
      expect(find.text('New games unlocked!'), findsNothing, reason: 'a beat');
      await frames(tester, const Duration(seconds: 2));
      expect(find.text('New games unlocked!'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text("Chigüi's conga"),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('The Great Capyscape'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text("Let's play!"));
      await tester.pumpAndSettle();
      // Back to the list, where both cards are open now.
      expect(find.text('What shall we play?'), findsOneWidget);
      expect(find.text('Earn a medal in any game to unlock it'), findsNothing);

      // A second medal (another game) does not announce it again.
      pet.finishRound(0, achievement: Achievement.capybaraEye);
      await tester.pumpWidget(const SizedBox());
      pet.finishRound(0);
      await show(tester, MathScreen(controller: pet, random: Random(2)));
      expect(find.text('New games unlocked!'), findsNothing);
    });

    testWidgets('leaving before the announcement shows still gets it, once, '
        'on the list', (tester) async {
      final pet = await controller();
      await show(tester, GamesScreen(controller: pet));
      await tester.tap(find.text('Maths class'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sums to 10'));
      await tester.pump();
      final sum = RegExp(r'^(\d+) ([+\-\u2212\u00d7]) (\d+)');
      for (var q = 0; q < mathQuestions; q++) {
        final text = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .firstWhere(sum.hasMatch);
        final m = sum.firstMatch(text)!;
        final x = int.parse(m[1]!);
        final y = int.parse(m[3]!);
        final answer = switch (m[2]) {
          '+' => x + y,
          '\u00d7' => x * y,
          _ => x - y,
        };
        await tester.tap(find.byKey(ValueKey('answer-$answer')));
        await frames(tester, const Duration(seconds: 1));
      }
      await frames(tester, const Duration(milliseconds: 300));
      expect(find.text('Great game!'), findsOneWidget);
      expect(find.text('New games unlocked!'), findsNothing);

      // Off to the list of games within the first second.
      await tester.ensureVisible(find.text('Other games'));
      await tester.tap(find.text('Other games'));
      await tester.pumpAndSettle();
      expect(find.text('New games unlocked!'), findsOneWidget);
      await tester.tap(find.text("Let's play!"));
      await tester.pumpAndSettle();
      expect(find.text('New games unlocked!'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('New games unlocked!'), findsNothing);
    });

    testWidgets('a round pays a coin per five fruits, up to the daily limit', (
      tester,
    ) async {
      final pet = await controller();
      pet.finishRound(maxMinigameCoinsPerDay - 2);
      expect(pet.state.coins, maxMinigameCoinsPerDay - 2);

      // 27 fruits eaten and a line of 28, on the last heart, with a stone
      // right ahead: five coins' worth, but the day only has two left.
      final game = CongaGame(cols: 12, rows: 18, random: Random(3))
        ..start()
        ..fruitEaten = 27
        ..longest = 28
        ..hearts = 1;
      game.stones.add((game.line.first.$1 + 1, game.line.first.$2));
      await show(tester, CongaScreen(controller: pet, game: game));
      await tester.tap(find.text('Start'));
      await tester.pump();
      await frames(tester, const Duration(seconds: 1));
      expect(
        find.text('That\'s enough bumps! Shall we start again?'),
        findsOne,
      );
      await frames(tester, const Duration(seconds: 3));

      expect(find.text('Great game!'), findsOneWidget);
      expect(find.text('Longest line: 28 · Fruit: 27'), findsOneWidget);
      expect(find.text('New record: 28!'), findsOneWidget);
      expect(pet.state.congaRecord, 28);
      expect(pet.state.coins, maxMinigameCoinsPerDay);
      expect(find.text('+2 coins'), findsOneWidget);
      expect(find.textContaining('piggy bank is full'), findsOneWidget);
      expect(find.text('Again'), findsOneWidget);
      expect(find.text('Leave'), findsOneWidget);

      await tester.tap(find.text('Again'));
      await tester.pump();
      expect(find.text('Tap to start'), findsOneWidget);
      expect(find.text('Your record: 28'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    /// Pushes the conga over an empty screen, as the games list does.
    Future<void> pushConga(
      WidgetTester tester,
      PetController pet,
      CongaGame game,
    ) async {
      await show(tester, const SizedBox());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => CongaScreen(controller: pet, game: game),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start'));
      await tester.pump();
    }

    /// A round under way, frozen: 12 fruit eaten and a line of 13.
    CongaGame frozenGame() => CongaGame(cols: 12, rows: 18, random: Random(3))
      ..start()
      ..fruitEaten = 12
      ..longest = 13
      ..pause = 1000;

    testWidgets('the games list shows the unlocked card when it comes back', (
      tester,
    ) async {
      final pet = await controller();
      await show(tester, GamesScreen(controller: pet));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const Text('x')),
        ),
      );
      await tester.pumpAndSettle();
      pet.finishRound(0, achievement: Achievement.capybaraEye);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('Earn a medal in any game to unlock it'), findsNothing);
    });

    testWidgets('the system back button mid-round still pays, once', (
      tester,
    ) async {
      final pet = await controller();
      await pushConga(tester, pet, frozenGame());
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CongaScreen), findsNothing);
      expect(pet.state.coins, 2);
      expect(pet.state.congaRecord, 13);
      expect(pet.state.level(Need.fun), greaterThan(PetState.initialLevel));
    });

    testWidgets('leaving from the pause pays once', (tester) async {
      final pet = await controller();
      await pushConga(tester, pet, frozenGame());
      await tester.tap(find.byKey(const ValueKey('conga-pause')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('conga-leave')));
      await tester.pumpAndSettle();
      expect(find.byType(CongaScreen), findsNothing);
      expect(pet.state.coins, 2);
      expect(pet.state.congaRecord, 13);
    });

    testWidgets('pausing stops the line until the next tap', (tester) async {
      final pet = await controller();
      final game = CongaGame(cols: 12, rows: 18, random: Random(3))..start();
      await show(tester, CongaScreen(controller: pet, game: game));
      await tester.tap(find.text('Start'));
      await tester.pump();
      await frames(tester, const Duration(seconds: 1));
      final moved = game.line.first;
      expect(moved, isNot((6, 9)));

      await tester.tap(find.byKey(const ValueKey('conga-pause')));
      await tester.pump();
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Keep going'), findsOneWidget);
      await frames(tester, const Duration(seconds: 2));
      expect(game.line.first, moved);

      await tester.tapAt(tester.getCenter(find.text('Keep going')));
      await frames(tester, const Duration(seconds: 1));
      expect(find.text('Paused'), findsNothing);
      expect(game.line.first, isNot(moved));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('filling the pond ends the round with the full-pond phrase', (
      tester,
    ) async {
      final pet = await controller();
      final game = CongaGame(cols: 2, rows: 2, random: Random(1))..start();
      game.fruit = (0, 1);
      game.step();
      game.turn(1);
      game.fruit = (0, 0);
      game.step();
      game.turn(1);
      game.fruit = (1, 0);
      await show(tester, CongaScreen(controller: pet, game: game));
      await tester.tap(find.text('Start'));
      await tester.pump();
      await frames(tester, const Duration(seconds: 1));
      expect(game.full, isTrue);
      expect(
        find.text('Not one more capybara fits in the pond!'),
        findsOneWidget,
      );
      await frames(tester, const Duration(seconds: 3));
      expect(find.text('Great game!'), findsOneWidget);
      expect(find.text('Longest line: 4 · Fruit: 3'), findsOneWidget);
      expect(find.text('New record: 4!'), findsOneWidget);
      expect(pet.state.congaRecord, 4);
    });
  });
}
