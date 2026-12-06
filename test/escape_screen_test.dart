import 'dart:async';
import 'dart:math';

import 'package:chigui_game/data/json_game_repository.dart';
import 'package:chigui_game/game/achievements.dart';
import 'package:chigui_game/game/pet_controller.dart';
import 'package:chigui_game/game/pet_state.dart';
import 'package:chigui_game/l10n/app_localizations.dart';
import 'package:chigui_game/game/rules.dart'
    show escapeContinueCost, maxMinigameCoinsPerDay;
import 'package:chigui_game/minigame/catch_game.dart' show FruitKind;
import 'package:chigui_game/minigame/conga_screen.dart';
import 'package:chigui_game/minigame/escape_game.dart';
import 'package:chigui_game/minigame/escape_screen.dart';
import 'package:chigui_game/minigame/game_parts.dart'
    show gamesAnnouncementOwed;
import 'package:chigui_game/ui/conga_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(1080, 2340),
  }) async {
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen,
      ),
    );
  }

  Future<void> frames(WidgetTester tester, Duration duration) async {
    const frame = Duration(milliseconds: 50);
    for (var t = Duration.zero; t < duration; t += frame) {
      await tester.pump(frame);
    }
  }

  /// Pushes the game over an empty screen, as the games list does.
  Future<void> push(
    WidgetTester tester,
    PetController pet, [
    EscapeGame? game,
  ]) async {
    await show(tester, const SizedBox());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => EscapeScreen(controller: pet, game: game),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A run under way: past the zoo's banner with 7300 points (five coins).
  EscapeGame underway({int score = 7300}) {
    final game = EscapeGame(random: Random(2))
      ..score = score
      ..update(escapeStageIntro + 0.1);
    return game;
  }

  testWidgets('the intro offers the two difficulties, Normal first', (
    tester,
  ) async {
    final pet = await controller();
    await show(tester, EscapeScreen(controller: pet));
    expect(find.text('The Great Capyscape'), findsOneWidget);
    expect(find.text('Gets harder stage by stage'), findsOneWidget);
    expect(
      find.text("This is the Dark Souls of shoot-'em-ups"),
      findsOneWidget,
    );
    expect(find.text('Where do you start?'), findsNothing);

    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.byType(Heart), findsNWidgets(3));
    await tester.pumpWidget(const SizedBox());

    await show(tester, EscapeScreen(controller: pet));
    await tester.tap(find.byKey(const ValueKey('escape-difficulty-legend')));
    await tester.pump();
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.byType(Heart), findsOneWidget, reason: 'Legend: one heart');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a later stage reached before can be paid for, never beyond '
      'the coins, and is free after leaving a run', (tester) async {
    final pet = await controller();
    pet.finishRound(7, escapeStage: 2);
    expect(pet.state.coins, 7);
    await show(tester, EscapeScreen(controller: pet));
    expect(find.text('Where do you start?'), findsOneWidget);
    expect(find.text('The zoo'), findsOneWidget);
    expect(find.text('The forest: 5 coins'), findsOneWidget);
    expect(find.text('The pond: 5 coins'), findsOneWidget);
    expect(find.textContaining('middle of the pond'), findsNothing);
    expect(find.text('Not enough coins'), findsNothing);

    await tester.ensureVisible(find.text('The pond: 5 coins'));
    await tester.tap(find.text('The pond: 5 coins'));
    await tester.pump();
    expect(pet.state.coins, 2);
    expect(find.text('The pond'), findsWidgets, reason: 'the banner');
    await tester.pumpWidget(const SizedBox());

    // Two coins left: neither later stage is affordable.
    await show(tester, EscapeScreen(controller: pet));
    expect(find.text('Not enough coins'), findsNWidgets(2));
    final pond = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('The pond: 5 coins'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ),
    );
    expect(pond.onPressed, isNull);
    await tester.pumpWidget(const SizedBox());

    // After leaving a run on purpose, the next start is free.
    pet.leftEscapeRun();
    await show(tester, EscapeScreen(controller: pet));
    await tester.ensureVisible(find.text('The pond: free!'));
    await tester.tap(find.text('The pond: free!'));
    await tester.pump();
    expect(pet.state.coins, 2);
    expect(pet.state.escapeLeftRun, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a bite makes Chigüi say ouch, and the hearts show it', (
    tester,
  ) async {
    final pet = await controller();
    final game = underway(score: 0);
    game.enemies.add(
      Enemy(Beast.lion, x: game.px, y: game.py)
        ..mode = EnemyMode.diving
        ..startX = game.px
        ..startY = game.py
        ..aimX = game.px
        ..age = 1,
    );
    await show(tester, EscapeScreen(controller: pet, game: game));
    await tester.tap(find.text('Start'));
    await tester.pump();
    await frames(tester, const Duration(milliseconds: 300));
    expect(find.text('Ouch!'), findsOneWidget);
    expect(game.hearts, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a run that ends pays once, and keeps the best and furthest', (
    tester,
  ) async {
    final pet = await controller();
    final game = underway()..hearts = 1;
    game.enemies.add(
      Enemy(Beast.lion, x: game.px, y: game.py)
        ..mode = EnemyMode.diving
        ..startX = game.px
        ..startY = game.py
        ..aimX = game.px
        ..age = 1,
    );
    await show(tester, EscapeScreen(controller: pet, game: game));
    await tester.tap(find.text('Start'));
    await tester.pump();
    await frames(tester, const Duration(seconds: 1));
    expect(find.text('Phew, so close! Again?'), findsOneWidget);
    await frames(tester, const Duration(seconds: 3));

    expect(find.text('Great game!'), findsOneWidget);
    expect(find.text('7300 points · The zoo'), findsOneWidget);
    expect(find.text('New best: 7300!'), findsOneWidget);
    expect(find.text('+5 coins'), findsOneWidget);
    expect(pet.state.coins, 5);
    expect(pet.state.escapeBest, 7300);
    expect(pet.state.escapeFurthest, 0);
    expect(pet.state.escapeLaps, 0);

    // Again goes back to choosing where to start, in the zoo.
    await tester.tap(find.text('Again'));
    await tester.pump();
    expect(find.text('Best: 7300'), findsOneWidget);
    expect(pet.state.coins, 5, reason: 'nothing paid twice');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the system back button mid-run still pays, once', (
    tester,
  ) async {
    final pet = await controller();
    await push(tester, pet, underway(score: 2500));
    await tester.tap(find.text('Start'));
    await tester.pump();
    await frames(tester, const Duration(milliseconds: 500));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(EscapeScreen), findsNothing);
    expect(pet.state.coins, 2);
    expect(pet.state.escapeBest, 2500);
    expect(pet.state.level(Need.fun), greaterThan(PetState.initialLevel));
  });

  testWidgets('pausing stops everything; leaving from the pause pays once', (
    tester,
  ) async {
    final pet = await controller();
    final game = underway(score: 3400);
    await push(tester, pet, game);
    await tester.tap(find.text('Start'));
    await tester.pump();
    await frames(tester, const Duration(milliseconds: 500));
    final time = game.time;
    expect(time, greaterThan(escapeStageIntro));

    await tester.tap(find.byKey(const ValueKey('escape-pause')));
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
    await frames(tester, const Duration(seconds: 2));
    expect(game.time, time);

    await tester.tap(find.byKey(const ValueKey('escape-resume')));
    await frames(tester, const Duration(milliseconds: 500));
    expect(find.text('Paused'), findsNothing);
    expect(game.time, greaterThan(time));

    await tester.tap(find.byKey(const ValueKey('escape-pause')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('escape-leave')));
    await tester.pumpAndSettle();
    expect(find.byType(EscapeScreen), findsNothing);
    expect(pet.state.coins, 3);
    expect(pet.state.escapeBest, 3400);
    expect(pet.state.escapeLeftRun, isTrue, reason: 'next later start free');
  });

  testWidgets('both pause buttons have a screen-reader label', (tester) async {
    final handle = tester.ensureSemantics();
    final pet = await controller();
    await show(tester, EscapeScreen(controller: pet));
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.bySemanticsLabel('Pause'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await show(tester, CongaScreen(controller: pet));
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.tapAt(const Offset(180, 300));
    await tester.pump();
    expect(find.bySemanticsLabel('Pause'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    handle.dispose();
  });

  testWidgets('the d-pad and the fire button move Chigüi and throw fruit', (
    tester,
  ) async {
    final pet = await controller();
    final game = underway(score: 0);
    await show(tester, EscapeScreen(controller: pet, game: game));
    await tester.tap(find.text('Start'));
    await tester.pump();
    final x = game.px;
    final y = game.py;

    // Held on the right arm, then slid to the up-left corner.
    final pad = tester.getRect(find.byKey(const ValueKey('escape-pad')));
    final touch = await tester.startGesture(
      pad.center + Offset(pad.width * 0.3, 0),
    );
    await frames(tester, const Duration(milliseconds: 500));
    expect(game.px, greaterThan(x));
    expect(game.py, y);
    await touch.moveTo(pad.center + Offset(-pad.width * 0.3, -pad.width * 0.3));
    final x2 = game.px;
    await frames(tester, const Duration(milliseconds: 500));
    expect(game.px, lessThan(x2));
    expect(game.py, lessThan(y), reason: 'a diagonal moves on both axes');
    await touch.up();
    final stopped = game.px;
    await frames(tester, const Duration(milliseconds: 300));
    expect(game.px, stopped);

    expect(game.shots, isEmpty);
    final fire = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('escape-fire'))),
    );
    await frames(tester, const Duration(milliseconds: 500));
    expect(game.shots.length, inInclusiveRange(2, escapeMaxShots));
    await fire.up();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('arrow keys and space work on computers', (tester) async {
    final pet = await controller();
    final game = underway(score: 0);
    await show(tester, EscapeScreen(controller: pet, game: game));
    await tester.tap(find.text('Start'));
    await tester.pump();
    final x = game.px;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await frames(tester, const Duration(milliseconds: 400));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    expect(game.px, lessThan(x));
    expect(game.shots, isNotEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  /// A game at the last boss with one fruit left to fill, and fruit thrown
  /// well, so the boss fight is a golden-aim one.
  EscapeGame lastBoss() {
    final game = EscapeGame(random: Random(4), startStage: 3)
      ..update(escapeStageIntro + 0.1)
      ..score = 4000
      ..hearts = 3
      ..fightThrown = 1
      ..boss = (Boss(Beast.gull, 3)
        ..hp = 1
        ..enter = 1)
      ..phase = EscapePhase.boss;
    // The last fruit, on its way up.
    game.shots.add(Shot(FruitKind.orange, game.px, 8));
    return game;
  }

  testWidgets('getting home earns two medals and counts a lap', (
    tester,
  ) async {
    final pet = await controller();
    final game = lastBoss();
    await show(tester, EscapeScreen(controller: pet, game: game));
    await tester.tap(find.text('Start'));
    await tester.pump();
    await frames(tester, const Duration(seconds: 4));
    expect(find.text('Home at last!'), findsOneWidget);
    await frames(tester, const Duration(seconds: 3));

    expect(game.won, isTrue);
    expect(find.text('Great game!'), findsOneWidget);
    expect(find.textContaining('Back home'), findsOneWidget);
    expect(find.textContaining('Golden aim'), findsOneWidget);
    expect(pet.state.achievements, {
      Achievement.backHome,
      Achievement.goldenAim,
    });
    expect(pet.state.escapeLaps, 1);
    expect(pet.state.escapeFurthest, 3);
    expect(pet.state.escapeBest, 5000);
    expect(pet.state.coins, 5);
    await tester.tap(find.text('Again'));
    await tester.pump();
    expect(find.text('Lap 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('works in Spanish and with reduced motion', (tester) async {
    final pet = await controller();
    tester.platformDispatcher.localesTestValue = const [Locale('es')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await show(tester, EscapeScreen(controller: pet, game: underway()));
    await tester.tap(find.byType(FilledButton).first);
    await tester.pump();
    await frames(tester, const Duration(seconds: 2));
    expect(find.byType(EscapeScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the play area fits short phones and landscape phones', (
    tester,
  ) async {
    final pet = await controller();
    for (final size in const [
      Size(360, 740),
      Size(360, 640),
      Size(320, 568),
      Size(740, 360),
      Size(1280, 720),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: EscapeScreen(controller: pet, game: underway(score: 123456)),
        ),
      );
      await tester.ensureVisible(find.text('Start'));
      await tester.tap(find.text('Start'));
      await frames(tester, const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull, reason: '$size');
      // The field keeps a decent size, and the controls stay on screen.
      final field = tester.getSize(find.byType(ClipRRect).last);
      expect(field.height, greaterThan(size.height > 400 ? 330 : 300));
      for (final key in ['escape-pad', 'escape-fire', 'escape-pause']) {
        final rect = tester.getRect(find.byKey(ValueKey(key)));
        expect(rect.right, lessThanOrEqualTo(size.width + 0.5), reason: key);
        expect(rect.bottom, lessThanOrEqualTo(size.height + 0.5), reason: key);
        expect(rect.left, greaterThanOrEqualTo(-0.5), reason: key);
      }
      expect(find.text('123456'), findsOneWidget, reason: 'the score shows');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the furthest stage is kept as soon as a stage is cleared', (
    tester,
  ) async {
    final pet = await controller();
    pet.reachedEscapeStage(0);
    expect(pet.state.escapeFurthest, 0);
    final game = lastBoss();
    final boss = game.boss!;
    // The same fight, but in the zoo.
    game
      ..stage = 0
      ..furthest = 0
      ..boss = (Boss(Beast.lion, 3)
        ..hp = 1
        ..enter = 1);
    expect(boss.hp, 1);
    await show(tester, EscapeScreen(controller: pet, game: game));
    await tester.tap(find.text('Start'));
    await tester.pump();
    await frames(tester, const Duration(seconds: 4));
    expect(game.stage, 1);
    expect(pet.state.escapeFurthest, 1, reason: 'saved before the run ends');
    expect(pet.state.coins, 0, reason: 'paid only once, at the end');
    pet.reachedEscapeStage(0);
    expect(pet.state.escapeFurthest, 1, reason: 'never goes back');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a paid start works with the daily coins used up', (
    tester,
  ) async {
    final pet = await controller();
    pet.finishRound(maxMinigameCoinsPerDay, escapeStage: 2);
    expect(pet.minigameCoinsLeft, 0);
    expect(pet.state.coins, maxMinigameCoinsPerDay);
    await show(tester, EscapeScreen(controller: pet));
    expect(find.textContaining('piggy bank is full'), findsNothing);
    await tester.tap(find.text('The pond: 5 coins'));
    await tester.pump();
    expect(pet.state.coins, maxMinigameCoinsPerDay - escapeContinueCost);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('leaving during the banner does not count as a game played', (
    tester,
  ) async {
    final pet = await controller();
    final fun = pet.state.level(Need.fun);
    await push(tester, pet, EscapeGame(random: Random(1)));
    await tester.tap(find.text('Start'));
    await tester.pump();
    await frames(tester, const Duration(milliseconds: 500));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(pet.state.level(Need.fun), fun);
  });
}
