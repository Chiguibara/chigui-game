import 'dart:convert';

import 'package:chigui_game/data/json_game_repository.dart';
import 'package:chigui_game/game/achievements.dart';
import 'package:chigui_game/game/catalog.dart';
import 'package:chigui_game/game/game_event.dart';
import 'package:chigui_game/game/pet_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 10, 12, 12);

  Future<JsonGameRepository> repoWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return JsonGameRepository(
      await SharedPreferences.getInstance(),
      clock: () => now,
    );
  }

  test('has no state on first launch', () async {
    expect(await (await repoWith({})).loadState(), isNull);
  });

  test('round-trips the full state', () async {
    final repo = await repoWith({});
    final saved = PetState(
      needs: {Need.food: 0.3, Need.affection: 0.6, Need.fun: 0.9},
      updatedAt: now,
      seed: 7,
      pottyUrgeSince: now.subtract(const Duration(minutes: 5)),
      messes: 2,
      recentAccidents: [now.subtract(const Duration(hours: 1))],
      lastMealServed: now.subtract(const Duration(hours: 2)),
      missedMealsInARow: 1,
      sick: true,
      awakeUntil: now.add(const Duration(hours: 1)),
      coins: 12,
      stepsToday: 3400,
      tapStepsToday: 1200,
      minigameCoinsToday: 12,
      minigameDay: now,
      stepsDay: now,
      owned: {'beanie', 'stickerStar'},
      equipped: {Slot.head: 'beanie'},
      stuckStickers: {'stickerStar'},
      seenStickers: {'stickerStar'},
      seenNotes: '1a2b3c4d',
      achievements: {Achievement.collector, Achievement.mathWhiz},
      messyAt: now.subtract(const Duration(days: 4)),
      leftAt: now.subtract(const Duration(days: 3)),
      inShelter: true,
      foodLeft: 3,
      care: {Care.food, Care.call},
      careDay: now,
      careDays: 2,
      cameBackAt: now.subtract(const Duration(days: 9)),
      goodSince: now.subtract(const Duration(days: 20)),
      bestFriends: true,
      congaRecord: 37,
      escapeBest: 12400,
      escapeFurthest: 2,
      escapeLaps: 3,
    );
    await repo.saveState(saved);

    final loaded = (await repo.loadState())!;
    expect(
      JsonGameRepository.encodeState(loaded),
      JsonGameRepository.encodeState(saved),
    );
  });

  test('reads a version 1 save, defaulting the new fields', () async {
    final repo = await repoWith({
      JsonGameRepository.stateKey: jsonEncode({
        'schemaVersion': 1,
        'updatedAt': now.toIso8601String(),
        'needs': {'food': 0.4, 'affection': 0.5, 'fun': 0.6},
      }),
    });

    final state = (await repo.loadState())!;
    expect(state.level(Need.food), 0.4);
    expect(state.messes, 0);
    expect(state.sick, isFalse);
    expect(state.awakeUntil, isNull);
    // Saves from before stickers were announced know all of today's.
    expect(state.seenStickers, {for (final item in stickers) item.id});
    // Saves from before the notes were shown see them once.
    expect(state.seenNotes, isNull);
    // Saves from before the conga have no record yet.
    expect(state.congaRecord, 0);
    // Saves from before the Capyscape start with nothing.
    expect(
      [state.escapeBest, state.escapeFurthest, state.escapeLaps],
      [0, 0, 0],
    );
  });

  test('a corrupt furthest stage is kept within the four stages', () async {
    for (final (saved, expected) in [(99, 3), (-2, 0), ('x', 0), (2, 2)]) {
      final repo = await repoWith({
        JsonGameRepository.stateKey: jsonEncode({
          'needs': {'food': 0.5},
          'escapeFurthest': saved,
        }),
      });
      expect((await repo.loadState())!.escapeFurthest, expected);
    }
  });

  test('fills missing or invalid fields with defaults', () async {
    final repo = await repoWith({
      JsonGameRepository.stateKey: jsonEncode({
        'needs': {'food': 'lots', 'affection': 7},
        'messes': -3,
        'recentAccidents': ['nope', now.toIso8601String()],
      }),
    });

    final state = (await repo.loadState())!;
    expect(state.level(Need.food), PetState.initialLevel);
    expect(state.level(Need.affection), 1);
    expect(state.messes, 0);
    expect(state.recentAccidents, hasLength(1));
    expect(state.updatedAt, now);
  });

  test('drops unknown items and items worn but not owned', () async {
    final repo = await repoWith({
      JsonGameRepository.stateKey: jsonEncode({
        'owned': ['beanie', 'jetpack'],
        'equipped': {'head': 'beanie', 'face': 'geekGlasses', 'tail': 'x'},
      }),
    });

    final state = (await repo.loadState())!;
    expect(state.owned, {'beanie'});
    expect(state.equipped, {Slot.head: 'beanie'});
  });

  test('wears items in their current slot', () async {
    // Before 1.0.4 the skateboard was a side item, worn with a seat.
    final repo = await repoWith({
      JsonGameRepository.stateKey: jsonEncode({
        'owned': ['balloon', 'skateboard', 'crocodile'],
        'equipped': {'side': 'skateboard', 'seat': 'crocodile'},
      }),
    });

    final state = (await repo.loadState())!;
    expect(state.equipped, {Slot.seat: 'crocodile'});
  });

  test('keeps an unreadable save aside and reports no state', () async {
    final repo = await repoWith({JsonGameRepository.stateKey: '{not json'});

    expect(await repo.loadState(), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(
        '${JsonGameRepository.stateKey}${JsonGameRepository.corruptSuffix}',
      ),
      '{not json',
    );
  });

  group('event log', () {
    test('appends and filters by time', () async {
      final repo = await repoWith({});
      final early = GameEvent(
        EventType.snack,
        now.subtract(const Duration(hours: 2)),
      );
      final late = GameEvent(EventType.accident, now);
      await repo.addEvents([early]);
      await repo.addEvents([late]);

      expect(await repo.eventsSince(now.subtract(const Duration(days: 1))), [
        early,
        late,
      ]);
      expect(await repo.eventsSince(now.subtract(const Duration(hours: 1))), [
        late,
      ]);
    });

    test('drops entries older than 90 days', () async {
      final repo = await repoWith({});
      final old = GameEvent(
        EventType.snack,
        now.subtract(const Duration(days: 91)),
      );
      await repo.addEvents([old]);
      await repo.addEvents([GameEvent(EventType.vetVisit, now)]);

      final all = await repo.eventsSince(DateTime.utc(2000));
      expect(all, [GameEvent(EventType.vetVisit, now)]);
    });

    test('skips unreadable entries and recovers from a corrupt log', () async {
      final repo = await repoWith({
        JsonGameRepository.eventsKey: jsonEncode({
          'events': [
            {'type': 'unknown', 'at': now.toIso8601String()},
            {'type': 'snack', 'at': now.toIso8601String()},
          ],
        }),
      });
      expect(await repo.eventsSince(DateTime.utc(2000)), [
        GameEvent(EventType.snack, now),
      ]);

      final corrupt = await repoWith({JsonGameRepository.eventsKey: '['});
      expect(await corrupt.eventsSince(DateTime.utc(2000)), isEmpty);
      await corrupt.addEvents([GameEvent(EventType.snack, now)]);
      expect(await corrupt.eventsSince(DateTime.utc(2000)), hasLength(1));
    });
  });
}
