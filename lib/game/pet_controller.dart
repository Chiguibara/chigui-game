import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/game_repository.dart';
import 'achievements.dart';
import 'game_event.dart';
import 'catalog.dart';
import 'pet_state.dart';
import 'routine.dart' as routine;
import 'rules.dart' as rules;

/// Single source of truth for the pet. Every change is saved right away, with
/// its history events, so the player can leave at any moment.
class PetController extends ChangeNotifier {
  PetController._(
    this._repository,
    this._clock,
    PetState loaded, {
    this._debugOffset = Duration.zero,
    this.newPlayer = false,
  }) {
    _apply(rules.advance(loaded, now));
  }

  static Future<PetController> load(
    GameRepository repository, {
    DateTime Function()? clock,
  }) async {
    final now = (clock ?? DateTime.now)();
    final saved = await repository.loadState();
    // In development, a save from a skipped-ahead clock resumes at that time.
    final ahead = saved != null && kDebugMode && saved.updatedAt.isAfter(now)
        ? saved.updatedAt.difference(now)
        : Duration.zero;
    return PetController._(
      repository,
      clock ?? DateTime.now,
      saved ?? _freshPet(now),
      debugOffset: ahead,
      newPlayer: saved == null,
    );
  }

  static PetState _freshPet(DateTime now) =>
      PetState.fresh(now, seed: Random().nextInt(1 << 31));

  final GameRepository _repository;
  final DateTime Function() _clock;
  late PetState _state;
  Duration _debugOffset;

  /// There was no save: this is the player's first launch (or the save was
  /// unreadable), so there is nothing to tell about an update.
  final bool newPlayer;

  DateTime get now => _clock().add(_debugOffset);
  PetState get state => _state;

  Need? get wish => rules.wish(_state);

  /// Chigüi left a dirty home (see `rules.messesToLeave`).
  bool get gone => _state.gone;

  /// Days of care (fruit, a game, a call) still needed for Chigüi to come
  /// back.
  int get careDaysLeft => rules.careDaysLeft(_state);
  bool get asleep => rules.asleep(_state, now);
  bool get sleepy => rules.sleepy(_state, now);

  /// Class time: Chigüi studies, and petting turns the pages faster.
  bool get inSchool => routine.inSchool(now);
  routine.TimeWindow? get pendingMeal => rules.pendingMeal(_state, now);

  // Each action returns false when it did not apply.
  bool wake() => _apply(rules.wake(_state, now));
  bool pet() => _apply(rules.pet(_state, now));
  bool feed() => _apply(rules.feed(_state, now));
  bool takeToToilet() => _apply(rules.takeToToilet(_state, now));
  bool cleanUp() => _apply(rules.cleanUp(_state, now));
  bool visitVet() => _apply(rules.visitVet(_state, now));

  /// Called by the step counter (Android pedometer, or the dev panel).
  bool addSteps(int steps, {bool tapped = false}) =>
      _apply(rules.addSteps(_state, now, steps, tapped: tapped));
  int get tapStepsLeft => rules.tapStepsLeft(_state, now);
  int get stepsToday => rules.stepsOn(_state, now);
  int get walksToday => rules.walksToday(_state, now);
  rules.BuyResult canBuy(Item item) => rules.canBuy(_state, item, now);
  bool buy(Item item) => _apply(rules.buy(_state, now, item));
  void toggleWorn(Item item) => _apply((
    state: rules.toggleWorn(_state, item),
    events: const [],
    ok: true,
  ));
  List<Item> get looseStickers => rules.looseStickers(_state);
  void stickSticker(Item item) => _apply((
    state: rules.stickSticker(_state, item),
    events: const [],
    ok: true,
  ));
  List<Item> get newStickers => rules.newStickers(_state);
  void sawStickers() => _apply((
    state: rules.sawStickers(_state),
    events: const [],
    ok: true,
  ));

  /// The "What's new" notes with this fingerprint were shown (or skipped).
  void sawNotes(String fingerprint) => _apply((
    state: _state.copyWith(seenNotes: fingerprint),
    events: const [],
    ok: true,
  ));
  bool grantPack(Pack pack) => _apply(rules.grantPack(_state, now, pack));
  void syncPacks(Set<String> fromStore) =>
      _apply(rules.syncPacks(_state, now, fromStore));
  int get minigameCoinsLeft => rules.minigameCoinsLeft(_state, now);
  bool get canRename => rules.canRename(_state, now);
  DateTime get nextRename => rules.nextRename(_state, now);
  bool rename(String name) => _apply(rules.rename(_state, now, name));
  bool finishRound(
    int coins, {
    Achievement? achievement,
    Set<Achievement> alsoEarned = const {},
    int congaLength = 0,
    int escapeScore = 0,
    int escapeStage = 0,
    bool escapedHome = false,
  }) => _apply(
    rules.finishRound(
      _state,
      now,
      coins: coins,
      achievement: achievement,
      alsoEarned: alsoEarned,
      congaLength: congaLength,
      escapeScore: escapeScore,
      escapeStage: escapeStage,
      escapedHome: escapedHome,
    ),
  );

  /// What starting the Capyscape at [stage] costs; null if not reached yet.
  int? escapeStartCost(int stage) => rules.escapeStartCost(_state, stage);

  /// The Capyscape got to [stage]: kept at once, so a run that is cut short
  /// does not lose it.
  void reachedEscapeStage(int stage) {
    if (stage <= _state.escapeFurthest) return;
    _apply((
      state: _state.copyWith(escapeFurthest: stage),
      events: const [],
      ok: true,
    ));
  }

  /// A Capyscape run was left on purpose before it ended: the next start at
  /// a later stage is free.
  void leftEscapeRun() {
    if (_state.escapeLeftRun) return;
    _apply((
      state: _state.copyWith(escapeLeftRun: true),
      events: const [],
      ok: true,
    ));
  }

  /// Pays to start the Capyscape at [stage]; false if it is not reachable or
  /// the coins are short.
  bool payEscapeStart(int stage) =>
      _apply(rules.payEscapeStart(_state, now, stage));

  /// Catches up with the clock: call periodically and when the app resumes.
  void refresh() => _apply(rules.advance(_state, now));

  // Development only, to try the daily routine without waiting.

  /// Moves the clock forward in small steps, as if the game stayed open the
  /// whole time (so absence limits do not apply).
  void debugSkip(Duration duration) {
    assert(kDebugMode);
    const step = Duration(minutes: 5);
    final target = now.add(duration);
    final events = <GameEvent>[];
    var state = _state;
    while (now.isBefore(target)) {
      final left = target.difference(now);
      _debugOffset += left < step ? left : step;
      final outcome = rules.advance(state, now);
      state = outcome.state;
      events.addAll(outcome.events);
    }
    _apply((state: state, events: events, ok: true));
  }

  /// Jumps just past the next mealtime, potty, bedtime, or wake-up.
  void debugSkipToNextEvent() => debugSkip(
    routine.nextRoutineMoment(now, _state.seed).difference(now) +
        const Duration(seconds: 1),
  );

  /// Jumps straight to the next season (as time away, so absence limits
  /// apply), to try seasonal items.
  void debugJumpToNextSeason() {
    assert(kDebugMode);
    _debugOffset += nextSeasonStart(now).difference(now);
    refresh();
  }

  /// Free coins to try the shop.
  void debugAddCoins() {
    assert(kDebugMode);
    _apply((
      state: _state.copyWith(coins: _state.coins + 100),
      events: const [],
      ok: true,
    ));
  }

  /// Earns a minigame medal, which unlocks the conga and the Capyscape (see
  /// `?unlock=conga`).
  void debugUnlockConga() {
    assert(kDebugMode);
    if (_state.extraGamesUnlocked) return;
    _apply((
      state: _state.copyWith(
        achievements: {..._state.achievements, Achievement.capybaraEye},
      ),
      events: const [],
      ok: true,
    ));
  }

  /// Starts over with a new pet at the real time.
  void debugReset() {
    assert(kDebugMode);
    _debugOffset = Duration.zero;
    _apply((state: _freshPet(now), events: const [], ok: true));
  }

  bool _apply(rules.Outcome outcome) {
    _state = outcome.state;
    _repository.saveState(_state);
    _repository.addEvents(outcome.events);
    notifyListeners();
    return outcome.ok;
  }
}
