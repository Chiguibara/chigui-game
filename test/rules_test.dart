import 'package:chigui_game/game/achievements.dart';
import 'package:chigui_game/game/catalog.dart';
import 'package:chigui_game/game/game_event.dart';
import 'package:chigui_game/game/pet_state.dart';
import 'package:chigui_game/game/routine.dart';
import 'package:chigui_game/game/rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const seed = 42;
  // Monday 12 October 2026: meals 17:00 and 19:30, bedtime 21:00.
  final monday = DateTime(2026, 10, 12);
  DateTime at(int hour, [int minute = 0, int day = 12]) =>
      DateTime(2026, 10, day, hour, minute);
  final urges = scheduleFor(monday, seed).pottyUrges;

  PetState pet0(DateTime now, {double level = 0.8}) => PetState(
    needs: {for (final n in Need.values) n: level},
    updatedAt: now,
    seed: seed,
  );

  /// Advances in small steps, as if the game stayed open the whole time.
  Outcome play(PetState state, DateTime to) {
    final events = <GameEvent>[];
    var s = state;
    while (s.updatedAt.isBefore(to)) {
      final next = s.updatedAt.add(const Duration(minutes: 5));
      final o = advance(s, next.isBefore(to) ? next : to);
      s = o.state;
      events.addAll(o.events);
    }
    return (state: s, events: events, ok: true);
  }

  List<EventType> types(Outcome o) => [for (final e in o.events) e.type];

  group('needs', () {
    test('decay gently over time', () {
      final o = advance(pet0(at(9), level: 1), at(10));
      expect(
        o.state.level(Need.food),
        closeTo(1 - decayPerHour[Need.food]!, 1e-9),
      );
    });

    test('reach zero and stay there, without harming Chigüi', () {
      final o = advance(pet0(at(9), level: 1), at(9, 0, 30));
      for (final need in Need.values) {
        expect(o.state.level(need), 0);
      }
      expect(o.state.sick, isFalse);
    });

    test('a clock moved backwards counts as no time', () {
      final o = advance(pet0(at(12), level: 0.7), at(7));
      expect(o.state.level(Need.food), 0.7);
      expect(o.events, isEmpty);
    });
  });

  group('potty', () {
    test('Chigüi needs the toilet at the urge time', () {
      final o = play(pet0(at(16)), urges.first.add(const Duration(minutes: 1)));
      expect(o.state.needsPotty, isTrue);
    });

    test('the toilet in time avoids an accident', () {
      final waiting = play(
        pet0(at(16)),
        urges.first.add(const Duration(minutes: 10)),
      ).state;
      final o = takeToToilet(waiting, waiting.updatedAt);
      expect(o.ok, isTrue);
      expect(types(o), [EventType.pottyInToilet]);
      final later = play(o.state, urges.first.add(const Duration(hours: 2)));
      expect(types(later), isNot(contains(EventType.accident)));
    });

    test('waiting too long causes an accident and a mess', () {
      final o = play(
        pet0(at(16)),
        urges.first.add(const Duration(minutes: 61)),
      );
      expect(types(o), contains(EventType.accident));
      expect(o.state.messes, 1);
      expect(o.state.needsPotty, isFalse);
    });

    test('cleaning removes a mess', () {
      final messy = pet0(at(12)).copyWith(messes: 2);
      final o = cleanUp(messy, at(12));
      expect(o.state.messes, 1);
      expect(types(o), [EventType.cleaned]);
    });
  });

  group('sickness', () {
    test('three accidents within a day make Chigüi sick', () {
      final u = urges.first;
      final s = pet0(u).copyWith(
        pottyUrgeSince: u,
        recentAccidents: [
          u.subtract(const Duration(hours: 3)),
          u.subtract(const Duration(hours: 2)),
        ],
      );
      final o = play(s, u.add(const Duration(minutes: 61)));
      expect(o.state.sick, isTrue);
      expect(types(o), contains(EventType.gotSick));
    });

    test('old accidents are forgotten', () {
      final u = urges.first;
      final s = pet0(u).copyWith(
        pottyUrgeSince: u,
        recentAccidents: [
          u.subtract(const Duration(hours: 30)),
          u.subtract(const Duration(hours: 25)),
        ],
      );
      expect(play(s, u.add(const Duration(minutes: 61))).state.sick, isFalse);
    });

    test('two missed meals in a row make Chigüi sick', () {
      final o = play(pet0(at(16, 50)), at(21, 5));
      expect(types(o).where((t) => t == EventType.mealMissed), hasLength(2));
      expect(o.state.sick, isTrue);
    });

    test('the vet cures Chigüi and resets the counters', () {
      final sick = pet0(
        at(12),
      ).copyWith(sick: true, missedMealsInARow: 2, recentAccidents: [at(11)]);
      final o = visitVet(sick, at(12));
      expect(o.state.sick, isFalse);
      expect(o.state.missedMealsInARow, 0);
      expect(o.state.recentAccidents, isEmpty);
      expect(types(o), [EventType.vetVisit]);
    });

    test('the vet does nothing for a healthy Chigüi', () {
      expect(visitVet(pet0(at(12)), at(12)).ok, isFalse);
    });
  });

  group('meals', () {
    test('feeding at mealtime is on time and avoids a missed meal', () {
      final o = feed(pet0(at(17, 10)), at(17, 10));
      expect(types(o), [EventType.mealOnTime]);
      expect(o.state.lastMealServed, at(17));
      final later = play(o.state, at(18, 40));
      expect(types(later), isNot(contains(EventType.mealMissed)));
    });

    test('a meal is never refused, even when full', () {
      final o = feed(pet0(at(17, 10), level: 1), at(17, 10));
      expect(o.ok, isTrue);
      expect(types(o), [EventType.mealOnTime]);
    });

    test('outside mealtime it is a snack, refused when full', () {
      expect(types(feed(pet0(at(12), level: 0.5), at(12))), [EventType.snack]);
      expect(feed(pet0(at(12), level: fullLevel), at(12)).ok, isFalse);
    });

    test('an on-time meal resets the missed-meals streak', () {
      final s = pet0(at(17, 10)).copyWith(missedMealsInARow: 1);
      expect(feed(s, at(17, 10)).state.missedMealsInARow, 0);
    });
  });

  group('night', () {
    test('Chigüi falls asleep alone at bedtime until morning', () {
      final s = pet0(at(20, 30));
      expect(asleep(s, at(20, 59)), isFalse);
      final o = play(s, at(21, 5));
      expect(asleep(o.state, at(21, 5)), isTrue);
      expect(o.state.level(Need.fun), greaterThan(0.7));
      expect(asleep(o.state, at(7, 59, 13)), isTrue);
      expect(asleep(o.state, at(8, 0, 13)), isFalse);
    });

    test('a new game at night starts with Chigüi asleep', () {
      final o = advance(pet0(at(1, 35, 13)), at(1, 35, 13));
      expect(asleep(o.state, at(1, 35, 13)), isTrue);
      expect(o.events, isEmpty);
    });

    test('after the routine paused, Chigüi is asleep at night too', () {
      // Last played on Sunday at 20:00: the routine paused on Monday at 20:00,
      // before Monday's bedtime.
      final o = advance(pet0(at(20, 0, 11)), at(1, 35, 13));
      expect(asleep(o.state, at(1, 35, 13)), isTrue);
    });

    test('sleeping never blocks anything, it wakes Chigüi up', () {
      final s = pet0(at(22), level: 0.5);
      expect(asleep(s, at(22)), isTrue);
      for (final o in [
        pet(s, at(22)),
        feed(s, at(22)),
        finishRound(s, at(22), coins: coinsForFruits(10)),
        wake(s, at(22)),
      ]) {
        expect(o.ok, isTrue);
        expect(asleep(o.state, at(22)), isFalse);
        expect(sleepy(o.state, at(22)), isTrue);
      }
      expect(finishRound(s, at(22), coins: coinsForFruits(10)).state.coins, 2);
    });

    test('an hour after the last thing done together, sleep again', () {
      final woken = pet(pet0(at(22)), at(22)).state;
      expect(asleep(woken, at(22, 59)), isFalse);
      final cuddled = pet(woken, at(22, 30)).state;
      expect(asleep(cuddled, at(23, 29)), isFalse);
      expect(asleep(cuddled, at(23, 30)), isTrue);
      expect(sleepy(cuddled, at(23, 30)), isFalse);
    });

    test('played with just before bedtime, Chigüi stays up a bit', () {
      final s = pet(pet0(at(20, 45)), at(20, 45)).state;
      expect(asleep(s, at(21, 10)), isFalse);
      expect(sleepy(s, at(21, 10)), isTrue);
      expect(asleep(s, at(21, 45)), isTrue);
    });

    test('waking an awake Chigüi does nothing', () {
      expect(wake(pet0(at(12)), at(12)).ok, isFalse);
      expect(sleepy(pet(pet0(at(12)), at(12)).state, at(12, 5)), isFalse);
    });

    test('bedtime is later before a free day', () {
      final friday = pet0(DateTime(2026, 10, 16, 21, 10));
      expect(asleep(friday, DateTime(2026, 10, 16, 21, 10)), isFalse);
      expect(asleep(friday, DateTime(2026, 10, 16, 21, 35)), isTrue);
      expect(asleep(friday, DateTime(2026, 10, 17, 8, 30)), isTrue);
      expect(asleep(friday, DateTime(2026, 10, 17, 9)), isFalse);
    });
  });

  group('time away', () {
    test('accidents pile up, but only one counts towards getting sick', () {
      final o = advance(pet0(at(16)), at(20, 59));
      final accidents = types(o).where((t) => t == EventType.accident);
      expect(accidents, hasLength(urges.length));
      expect(o.state.messes, urges.length);
      expect(o.state.recentAccidents.length, lessThanOrEqualTo(1));
      expect(types(o).where((t) => t == EventType.mealMissed), hasLength(1));
      expect(o.state.sick, isFalse);
    });

    test('mealtimes pause after a day without playing; accidents do not', () {
      final start = at(16);
      final o = advance(pet0(start), at(23, 0, 13));
      final pauseAt = start.add(routinePause);
      expect(
        o.events
            .where((e) => e.type == EventType.mealMissed)
            .every((e) => !e.at.isAfter(pauseAt)),
        isTrue,
      );
      expect(
        o.events.any(
          (e) => e.type == EventType.accident && e.at.isAfter(pauseAt),
        ),
        isTrue,
      );
      expect(o.state.sick, isFalse);
      expect(o.state.updatedAt, at(23, 0, 13));
    });
  });

  group('leaving a dirty home', () {
    /// The moment of the [n]th accident (from 1) on a game left closed
    /// from Monday 16:00.
    DateTime nthAccident(int n) => advance(
      pet0(at(16)),
      at(23, 0, 18),
    ).events.where((e) => e.type == EventType.accident).elementAt(n - 1).at;

    test('two huge poops left there: Chigüi leaves a while later', () {
      final sixth = nthAccident(messesToLeave);
      final before = advance(
        pet0(at(16)),
        sixth.add(const Duration(minutes: 59)),
      );
      expect(before.state.gone, isFalse);
      expect(before.state.messes, messesToLeave);

      final o = advance(pet0(at(16)), sixth.add(leaveAfter));
      expect(o.state.gone, isTrue);
      expect(o.state.leftAt, sixth.add(leaveAfter));
      expect(types(o), contains(EventType.leftHome));
      expect(o.state.messes, messesToLeave, reason: 'the poops stay');
      expect(o.state.needsPotty, isFalse);
      expect(o.state.sick, isFalse);

      // Nothing more piles up while Chigüi is gone.
      final later = advance(o.state, at(23, 0, 16));
      expect(later.state.messes, messesToLeave);
      expect(types(later), isNot(contains(EventType.accident)));
    });

    test('cleaning up in time keeps Chigüi home', () {
      final sixth = nthAccident(messesToLeave);
      var s = advance(pet0(at(16)), sixth).state;
      s = cleanUp(s, sixth.add(const Duration(minutes: 30))).state;
      expect(s.messes, messesToLeave - 1);
      expect(advance(s, sixth.add(leaveAfter * 2)).state.gone, isFalse);
    });

    PetState goneAt(DateTime when) {
      final s = advance(pet0(at(16)), when).state;
      expect(s.gone, isTrue);
      return s;
    }

    PetState cleanAll(PetState s, DateTime now) {
      while (s.messes > 0) {
        s = cleanUp(s, now).state;
      }
      return s;
    }

    PetState careFor(PetState s, DateTime now) {
      s = feed(s, now).state;
      s = finishRound(s, now, coins: 0).state;
      return pet(s, now).state;
    }

    test('while gone: fruit piles up, cuddles are calls, games still pay', () {
      var s = goneAt(at(23, 0, 14));
      final affection = s.level(Need.affection);
      for (var i = 0; i < maxFoodLeft + 2; i++) {
        s = feed(s, at(23, 1, 14)).state;
      }
      expect(s.foodLeft, maxFoodLeft);
      final called = pet(s, at(23, 2, 14));
      expect(called.ok, isTrue);
      expect(called.state.level(Need.affection), lessThanOrEqualTo(affection));
      final played = finishRound(called.state, at(23, 3, 14), coins: 3);
      expect(played.state.coins, 3);
      expect(played.state.careDays, 1);
      expect(wake(played.state, at(23, 4, 14)).ok, isFalse);
      expect(asleep(played.state, at(23, 4, 14)), isFalse);
    });

    test('a day of care and a clean spot bring Chigüi back next morning', () {
      var s = cleanAll(goneAt(at(23, 0, 14)), at(18, 0, 15));
      s = careFor(s, at(18, 0, 15));
      expect(advance(s, at(23, 0, 15)).state.gone, isTrue);

      final o = advance(s, at(10, 0, 16));
      expect(o.state.gone, isFalse);
      expect(types(o), contains(EventType.cameBack));
      final morning = scheduleFor(at(0, 0, 15), seed).wakeUp;
      expect(o.state.cameBackAt, morning);
      expect(o.state.foodLeft, 0);
    });

    test('with the poops still there, Chigüi comes back once cleaned', () {
      var s = careFor(goneAt(at(23, 0, 14)), at(18, 0, 15));
      s = advance(s, at(12, 0, 17)).state;
      expect(s.gone, isTrue);
      expect(s.inShelter, isFalse, reason: 'a day of care was done');
      final o = cleanUp(s, at(12, 5, 17));
      expect(o.state.messes, messesToLeave - 1);
      s = cleanAll(o.state, at(12, 5, 17));
      expect(s.gone, isFalse);
      expect(s.cameBackAt, at(12, 5, 17));
    });

    test('a care day needs fruit, a game and a call on the same day', () {
      var s = cleanAll(goneAt(at(23, 0, 14)), at(18, 0, 15));
      s = feed(s, at(18, 0, 15)).state;
      s = finishRound(s, at(18, 0, 15), coins: 0).state;
      s = pet(s, at(10, 0, 16)).state;
      expect(s.careDays, 0);
      expect(s.gone, isTrue);
    });

    test('days gone without care: the shelter, and three days back', () {
      var s = pet0(at(16)).copyWith(bestFriends: true);
      s = advance(s, at(23, 0, 14)).state;
      final leftAt = s.leftAt!;
      final o = advance(s, leftAt.add(shelterAfter));
      expect(o.state.inShelter, isTrue);
      expect(o.state.bestFriends, isFalse, reason: 'the sticker comes off');
      expect(types(o), contains(EventType.wentToShelter));

      s = cleanAll(o.state, at(18, 0, 18));
      expect(careDaysLeft(s), careDaysFromShelter);
      for (final day in [18, 19, 20]) {
        s = careFor(s, at(18, 0, day));
        s = advance(s, at(23, 0, day)).state;
        expect(s.gone, isTrue);
      }
      expect(careDaysLeft(s), 0);
      s = advance(s, at(12, 0, 21)).state;
      expect(s.gone, isFalse);
      expect(s.inShelter, isFalse);
      expect(s.level(Need.affection), 0, reason: 'a bit shy');
    });
  });

  group('best friends', () {
    /// Takes Chigüi to the toilet at every urge from [from] for [days] days.
    PetState goodDays(PetState s, int fromDay, int days) {
      for (var day = fromDay; day < fromDay + days; day++) {
        for (final urge in scheduleFor(at(0, 0, day), seed).pottyUrges) {
          s = takeToToilet(s, urge.add(const Duration(minutes: 1))).state;
        }
      }
      return s;
    }

    test('seven days in a row without a mess at bedtime', () {
      var s = goodDays(pet0(at(9)), 12, bestFriendsDays - 1);
      s = advance(s, at(23, 0, 12 + bestFriendsDays - 2)).state;
      expect(s.bestFriends, isFalse);
      s = goodDays(s, 12 + bestFriendsDays - 1, 1);
      final o = advance(s, at(23, 0, 12 + bestFriendsDays - 1));
      expect(o.state.bestFriends, isTrue);
      expect(types(o), contains(EventType.bestFriends));
    });

    test('a mess left at bedtime starts the run again', () {
      var s = goodDays(pet0(at(9)), 12, 3);
      // Day 15: no toilet, so a mess is left at bedtime.
      s = advance(s, at(23, 0, 15)).state;
      s = cleanUp(cleanUp(s, at(23, 1, 15)).state, at(23, 1, 15)).state;
      s = goodDays(s, 16, bestFriendsDays - 1);
      s = advance(s, at(23, 0, 16 + bestFriendsDays - 2)).state;
      expect(s.bestFriends, isFalse);
      s = goodDays(s, 16 + bestFriendsDays - 1, 1);
      s = advance(s, at(23, 0, 16 + bestFriendsDays - 1)).state;
      expect(s.bestFriends, isTrue);
    });
  });

  group('minigame', () {
    test('a round raises fun and earns a coin per five fruits', () {
      final o = finishRound(
        pet0(at(12), level: 0.4),
        at(12),
        coins: coinsForFruits(16),
      );
      expect(o.ok, isTrue);
      expect(o.state.level(Need.fun), closeTo(0.4 + playFunGain, 1e-9));
      expect(o.state.coins, 3, reason: 'one coin per five fruits');
      expect(types(o), [EventType.played]);
    });

    test('coins stop at the daily limit; playing stays fun', () {
      var s = pet0(at(12), level: 0.2);
      var total = 0;
      for (var i = 0; i < 4; i++) {
        s = finishRound(
          s,
          at(12, i),
          coins: coinsForFruits(50),
        ).state; // 10 coins each
        total = s.coins;
      }
      expect(total, maxMinigameCoinsPerDay);
      expect(minigameCoinsLeft(s, at(13)), 0);
      expect(s.level(Need.fun), 1.0, reason: "fun keeps rising");
      // A new day fills the piggy bank again.
      expect(minigameCoinsLeft(s, at(12, 0, 13)), maxMinigameCoinsPerDay);
      expect(
        finishRound(s, at(12, 0, 13), coins: coinsForFruits(50)).state.coins,
        maxMinigameCoinsPerDay + 10,
      );
    });

    test('playing with no fruit caught is still fun', () {
      final o = finishRound(
        pet0(at(12), level: 0.4),
        at(12),
        coins: coinsForFruits(0),
      );
      expect(o.state.level(Need.fun), greaterThan(0.4));
      expect(o.state.coins, 0);
    });

    test('a Capyscape run keeps the best score, furthest stage, and laps', () {
      var s = finishRound(
        pet0(at(12)),
        at(12),
        coins: 2,
        escapeScore: 2500,
        escapeStage: 1,
      ).state;
      expect([s.escapeBest, s.escapeFurthest, s.escapeLaps], [2500, 1, 0]);
      s = finishRound(
        s,
        at(13),
        coins: 0,
        escapeScore: 900,
        escapeStage: 0,
      ).state;
      expect([s.escapeBest, s.escapeFurthest], [2500, 1], reason: 'for good');
      s = finishRound(
        s,
        at(14),
        coins: 0,
        escapeScore: 30000,
        escapeStage: 3,
        escapedHome: true,
        achievement: Achievement.backHome,
        alsoEarned: {Achievement.goldenAim},
      ).state;
      expect([s.escapeBest, s.escapeFurthest, s.escapeLaps], [30000, 3, 1]);
      expect(
        s.achievements,
        containsAll([Achievement.backHome, Achievement.goldenAim]),
      );
    });

    test('a Capyscape run pays a coin per 1000 points, at most five', () {
      expect(coinsForEscape(999), 0);
      expect(coinsForEscape(1000), 1);
      expect(coinsForEscape(4999), 4);
      expect(coinsForEscape(5000), 5);
      expect(coinsForEscape(90000), escapeMaxCoinsPerRound);
    });

    test('starting the Capyscape later costs coins, never below zero', () {
      var s = pet0(at(12)).copyWith(coins: 6, escapeFurthest: 2);
      expect(escapeStartCost(s, 0), 0);
      expect(escapeStartCost(s, 1), escapeContinueCost);
      expect(escapeStartCost(s, 2), escapeContinueCost);
      expect(escapeStartCost(s, 3), isNull, reason: 'never reached');

      var o = payEscapeStart(s, at(12), 2);
      expect(o.ok, isTrue);
      expect(o.state.coins, 6 - escapeContinueCost);
      expect(payEscapeStart(s, at(12), 3).ok, isFalse);

      s = o.state;
      o = payEscapeStart(s, at(12), 2);
      expect(o.ok, isFalse, reason: 'one coin is not enough');
      expect(o.state.coins, 1);
    });

    test('after leaving a run on purpose, the next start is free', () {
      final s = pet0(
        at(12),
      ).copyWith(coins: 0, escapeFurthest: 2, escapeLeftRun: true);
      expect(escapeStartCost(s, 2), 0);
      final o = payEscapeStart(s, at(12), 2);
      expect(o.ok, isTrue);
      expect(o.state.coins, 0);
      expect(o.state.escapeLeftRun, isFalse, reason: 'used up');
      expect(escapeStartCost(o.state, 2), escapeContinueCost);
    });

    test('a conga round keeps the longest line as the record, for good', () {
      var s = finishRound(
        pet0(at(12)),
        at(12),
        coins: 1,
        congaLength: 23,
      ).state;
      expect(s.congaRecord, 23);
      s = finishRound(s, at(13), coins: 0, congaLength: 8).state;
      expect(s.congaRecord, 23, reason: 'a shorter line does not lower it');
      s = finishRound(s, at(14), coins: 0).state;
      expect(s.congaRecord, 23);
    });

    test(
      'any minigame medal unlocks the conga, but the collector does not',
      () {
        var s = pet0(at(12));
        expect(s.extraGamesUnlocked, isFalse);
        s = finishRound(
          s,
          at(12),
          coins: 0,
          achievement: Achievement.collector,
        ).state;
        expect(s.extraGamesUnlocked, isFalse);
        s = finishRound(
          s,
          at(13),
          coins: 0,
          achievement: Achievement.capybaraEye,
        ).state;
        expect(s.extraGamesUnlocked, isTrue);
      },
    );

    test('a flawless round earns its achievement, for good', () {
      final s = finishRound(
        pet0(at(16)),
        at(16),
        coins: 2,
        achievement: Achievement.mathWhiz,
      ).state;
      expect(s.achievements, {Achievement.mathWhiz});
      expect(
        finishRound(s, at(17), coins: 1).state.achievements,
        {Achievement.mathWhiz},
      );
    });
  });

  group('walks', () {
    test('tapped feet count for at most three walks a day', () {
      final o = addSteps(pet0(at(12)), at(12), 5000, tapped: true);
      expect(o.state.stepsToday, maxTapStepsPerDay);
      expect(o.state.coins, maxTapWalksPerDay * coinsPerWalk);
      expect(tapStepsLeft(o.state, at(12)), 0);
      expect(addSteps(o.state, at(13), 50, tapped: true).ok, isFalse);

      // Real steps still count, and the taps come back tomorrow.
      final walked = addSteps(o.state, at(14), 1000);
      expect(walked.ok, isTrue);
      expect(tapStepsLeft(walked.state, at(9, 0, 13)), maxTapStepsPerDay);
    });

    test('every 1000 steps is a walk: more fun and coins', () {
      final o = addSteps(pet0(at(12), level: 0.4), at(12), 2500);
      expect(o.ok, isTrue);
      expect(o.state.stepsToday, 2500);
      expect(o.state.coins, 2 * coinsPerWalk);
      expect(o.state.level(Need.fun), 1.0);
      expect(types(o), [EventType.walked, EventType.walked]);
    });

    test('every step raises fun a little', () {
      final o = addSteps(pet0(at(12), level: 0.4), at(12), 200);
      expect(o.ok, isFalse, reason: 'not a walk yet');
      expect(
        o.state.level(Need.fun),
        closeTo(0.4 + walkFunGain * 200 / stepsPerWalk, 1e-9),
      );
    });

    test('tapping until out of breath fills fun, even from its lowest', () {
      var s = pet0(at(12), level: 0);
      for (var i = 0; i < 1000 && tapStepsLeft(s, at(12)) > 0; i++) {
        s = addSteps(s, at(12), stepsPerFootTap, tapped: true).state;
      }
      expect(s.level(Need.fun), 1.0);
    });

    test('steps add up during the day', () {
      final first = addSteps(pet0(at(12)), at(12), 600).state;
      final o = addSteps(first, at(13), 600);
      expect(o.ok, isTrue);
      expect(stepsOn(o.state, at(13)), 1200);
      expect(o.state.coins, coinsPerWalk);
    });

    test('rewards stop at the daily cap; not walking costs nothing', () {
      final o = addSteps(pet0(at(12)), at(12), 50000);
      expect(o.state.coins, maxWalksPerDay * coinsPerWalk);
      expect(addSteps(o.state, at(12, 30), 1000).ok, isFalse);
    });

    test('a new day starts from zero', () {
      final yesterday = addSteps(pet0(at(12)), at(12), 900).state;
      final today = at(12, 0, 13);
      expect(stepsOn(yesterday, today), 0);
      final o = addSteps(yesterday, today, 200);
      expect(o.ok, isFalse);
      expect(o.state.stepsToday, 200);
    });
  });

  group('shop', () {
    final glasses = itemsById['geekGlasses']!;
    final beanie = itemsById['beanie']!;
    final headphones = itemsById['headphones']!;
    final ghost = itemsById['ghost']!; // Spooktober: in season on 12 Oct.
    final santaHat = itemsById['santaHat']!;
    final star = itemsById['stickerStar']!;
    PetState rich() => pet0(at(12), level: 0.4).copyWith(coins: 100);

    test('buying spends coins and puts the item on', () {
      final o = buy(rich(), at(12), glasses);
      expect(o.ok, isTrue);
      expect(o.state.coins, 100 - glasses.price);
      expect(o.state.owned, {'geekGlasses'});
      expect(o.state.equipped, {Slot.face: 'geekGlasses'});
      expect(types(o), [EventType.bought]);
    });

    test('cannot buy without enough coins, twice, or out of season', () {
      final poor = pet0(at(12)).copyWith(coins: 3);
      expect(canBuy(poor, glasses, at(12)), BuyResult.notEnoughCoins);
      final owned = buy(rich(), at(12), glasses).state;
      expect(canBuy(owned, glasses, at(12)), BuyResult.alreadyOwned);
      expect(canBuy(rich(), santaHat, at(12)), BuyResult.outOfSeason);
      expect(buy(rich(), at(12), santaHat).ok, isFalse);
    });

    test('seasonal items are a treat: they raise fun', () {
      final o = buy(rich(), at(12), ghost);
      expect(o.state.level(Need.fun), closeTo(0.4 + seasonalFunGain, 1e-9));
      expect(
        buy(rich(), at(12), glasses).state.level(Need.fun),
        closeTo(0.4, 1e-9),
      );
    });

    test('stickers are collected, not worn', () {
      final o = buy(rich(), at(12), star);
      expect(o.state.owned, {'stickerStar'});
      expect(o.state.equipped, isEmpty);
    });

    test('bought stickers lie loose until stuck in the album', () {
      final s = buy(rich(), at(12), star).state;
      expect(looseStickers(s), [star]);
      final stuck = stickSticker(s, star);
      expect(stuck.stuckStickers, {'stickerStar'});
      expect(looseStickers(stuck), isEmpty);
      final heart = itemsById['stickerHeart']!;
      expect(
        stickSticker(s, heart).stuckStickers,
        isEmpty,
        reason: 'not owned',
      );
      expect(stickSticker(s, beanie).stuckStickers, isEmpty);
    });

    test('stickers added by an update are new until seen', () {
      final s = rich();
      expect(newStickers(s), isEmpty, reason: 'knows today\'s stickers');
      final before = s.copyWith(seenStickers: {'stickerStar'});
      expect(newStickers(before), hasLength(stickers.length - 1));
      expect(newStickers(sawStickers(before)), isEmpty);
    });

    test('every sticker sits on an album page', () {
      expect(stickers.length, greaterThanOrEqualTo(56));
      for (final item in catalog) {
        expect(item.page != null, item.slot == Slot.sticker, reason: item.id);
      }
    });

    test('buying the last sticker earns the collector achievement', () {
      final last = stickers.last;
      final almost = rich().copyWith(
        owned: {
          for (final item in stickers)
            if (item != last) item.id,
        },
      );
      expect(almost.achievements, isEmpty);
      final s = buy(almost, at(12), last).state;
      expect(s.achievements, {Achievement.collector});
      // Accessories do not count.
      expect(buy(rich(), at(12), glasses).state.achievements, isEmpty);
    });

    test('one accessory per slot; owned ones can be swapped and removed', () {
      var s = buy(rich(), at(12), beanie).state;
      s = buy(s, at(12), headphones).state;
      expect(s.equipped, {Slot.head: 'headphones'});
      s = toggleWorn(s, beanie);
      expect(s.equipped, {Slot.head: 'beanie'});
      s = toggleWorn(s, beanie);
      expect(s.equipped, isEmpty);
      expect(toggleWorn(s, glasses).equipped, isEmpty, reason: 'not owned');
    });
  });

  group('name', () {
    test('a new game names Chigüi once for free, then once a month', () {
      var s = PetState.fresh(at(12), seed: 1);
      expect(canRename(s, at(12)), isTrue);
      s = rename(s, at(12), '  Pelusa  ').state;
      expect(s.name, 'Pelusa');
      expect(s.freeRename, isFalse);
      // The month's change is still there.
      s = rename(s, at(13), 'Bolita').state;
      expect(s.name, 'Bolita');
      expect(canRename(s, at(20)), isFalse);
      expect(rename(s, at(20), 'Otra').ok, isFalse);
      expect(nextRename(s, at(20)), DateTime(2026, 11));
      expect(canRename(s, DateTime(2026, 11, 1, 9)), isTrue);
    });

    test('saves from before names get the monthly change only', () {
      final s = pet0(at(12));
      expect(s.freeRename, isFalse);
      final renamed = rename(s, at(12), 'Pelusa').state;
      expect(canRename(renamed, at(13)), isFalse);
    });

    test('names are tidied and kept short; empty ones are refused', () {
      expect(cleanPetName('  Super   Chigüi '), 'Super Chigüi');
      expect(cleanPetName('A' * 30), 'A' * maxPetNameLength);
      expect(cleanPetName('   '), isNull);
      expect(rename(pet0(at(12)), at(12), ' ').ok, isFalse);
    });
  });

  group('wish', () {
    test('is null when every need is fine', () {
      expect(wish(pet0(at(12), level: 0.6)), isNull);
    });

    test('picks the lowest need under the threshold', () {
      final s = pet0(
        at(12),
      ).copyWith(needs: {Need.food: 0.4, Need.affection: 0.3, Need.fun: 0.45});
      expect(wish(s), Need.affection);
    });
  });
}
