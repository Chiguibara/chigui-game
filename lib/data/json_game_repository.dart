import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/achievements.dart';
import '../game/catalog.dart';
import '../game/game_event.dart';
import '../game/pet_state.dart';
import '../game/rules.dart' show cleanPetName, escapeStages;
import 'game_repository.dart';

/// Stores the pet and the history log as two versioned JSON documents in
/// `shared_preferences` (localStorage on web, a file on Windows,
/// SharedPreferences on Android).
///
/// Missing or invalid fields fall back to defaults. A document that cannot be
/// read at all is kept under a `.corrupt` key before starting over.
class JsonGameRepository implements GameRepository {
  JsonGameRepository(this._prefs, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static Future<JsonGameRepository> open() async =>
      JsonGameRepository(await SharedPreferences.getInstance());

  static const stateKey = 'save';
  static const eventsKey = 'events';
  static const corruptSuffix = '.corrupt';
  static const schemaVersion = 2;

  final SharedPreferences _prefs;
  final DateTime Function() _clock;

  @override
  Future<PetState?> loadState() async {
    final json = _readJson(stateKey);
    return json is Map<String, dynamic> ? decodeState(json) : null;
  }

  @override
  Future<void> saveState(PetState state) =>
      _write(stateKey, encodeState(state));

  @override
  Future<void> addEvents(List<GameEvent> events) async {
    if (events.isEmpty) return;
    final cutoff = _clock().subtract(eventRetention);
    final all = [
      ..._readEvents().where((e) => !e.at.isBefore(cutoff)),
      ...events,
    ];
    await _write(eventsKey, {
      'schemaVersion': schemaVersion,
      'events': [for (final e in all) _encodeEvent(e)],
    });
  }

  @override
  Future<List<GameEvent>> eventsSince(DateTime since) async =>
      _readEvents().where((e) => !e.at.isBefore(since)).toList();

  List<GameEvent> _readEvents() {
    final json = _readJson(eventsKey);
    final list = json is Map && json['events'] is List
        ? json['events'] as List
        : const [];
    return [for (final item in list) ?_decodeEvent(item)];
  }

  Object? _readJson(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } catch (error) {
      debugPrint('Unreadable "$key", starting over: $error');
      _prefs.setString('$key$corruptSuffix', raw);
      _prefs.remove(key);
      return null;
    }
  }

  Future<void> _write(String key, Object json) async {
    try {
      await _prefs.setString(key, jsonEncode(json));
    } catch (error) {
      // Keep playing; the next save will try again.
      debugPrint('Could not save "$key": $error');
    }
  }

  @visibleForTesting
  static Map<String, dynamic> encodeState(PetState s) => {
    'schemaVersion': schemaVersion,
    'updatedAt': _encodeTime(s.updatedAt),
    'seed': s.seed,
    'needs': {for (final e in s.needs.entries) e.key.name: e.value},
    'pottyUrgeSince': _encodeTime(s.pottyUrgeSince),
    'messes': s.messes,
    'recentAccidents': [for (final t in s.recentAccidents) _encodeTime(t)],
    'lastMealServed': _encodeTime(s.lastMealServed),
    'missedMealsInARow': s.missedMealsInARow,
    'sick': s.sick,
    'awakeUntil': _encodeTime(s.awakeUntil),
    'coins': s.coins,
    'stepsToday': s.stepsToday,
    'tapStepsToday': s.tapStepsToday,
    'minigameCoinsToday': s.minigameCoinsToday,
    'minigameDay': _encodeTime(s.minigameDay),
    'stepsDay': _encodeTime(s.stepsDay),
    'owned': s.owned.toList(),
    'equipped': {for (final e in s.equipped.entries) e.key.name: e.value},
    'stuckStickers': s.stuckStickers.toList(),
    'seenStickers': s.seenStickers.toList(),
    'ownedPacks': s.ownedPacks.toList(),
    'seenNotes': s.seenNotes,
    'achievements': [for (final a in s.achievements) a.name],
    'name': s.name,
    'renamedAt': _encodeTime(s.renamedAt),
    'freeRename': s.freeRename,
    'messyAt': _encodeTime(s.messyAt),
    'leftAt': _encodeTime(s.leftAt),
    'inShelter': s.inShelter,
    'foodLeft': s.foodLeft,
    'care': [for (final c in s.care) c.name],
    'careDay': _encodeTime(s.careDay),
    'careDays': s.careDays,
    'cameBackAt': _encodeTime(s.cameBackAt),
    'goodSince': _encodeTime(s.goodSince),
    'bestFriends': s.bestFriends,
    'congaRecord': s.congaRecord,
    'escapeBest': s.escapeBest,
    'escapeFurthest': s.escapeFurthest,
    'escapeLaps': s.escapeLaps,
    'escapeLeftRun': s.escapeLeftRun,
  };

  /// Reads any schema version so far; version 1 only had needs and
  /// `updatedAt`, and the rest default.
  @visibleForTesting
  PetState decodeState(Map<String, dynamic> json) {
    final needs = json['needs'] is Map ? json['needs'] as Map : const {};
    // Items no longer in the catalog are dropped.
    final owned = {
      if (json['owned'] case final List list)
        for (final id in list)
          if (id is String && itemsById.containsKey(id)) id,
    };
    final equipped = json['equipped'] is Map
        ? json['equipped'] as Map
        : const {};
    final accidents = json['recentAccidents'] is List
        ? json['recentAccidents'] as List
        : const [];
    return PetState(
      needs: {
        for (final need in Need.values)
          need: _level(needs[need.name]) ?? PetState.initialLevel,
      },
      updatedAt: _decodeTime(json['updatedAt']) ?? _clock(),
      seed: json['seed'] is int ? json['seed'] as int : 0,
      pottyUrgeSince: _decodeTime(json['pottyUrgeSince']),
      messes: _count(json['messes']),
      recentAccidents: [for (final t in accidents) ?_decodeTime(t)],
      lastMealServed: _decodeTime(json['lastMealServed']),
      missedMealsInARow: _count(json['missedMealsInARow']),
      sick: json['sick'] == true,
      awakeUntil: _decodeTime(json['awakeUntil']),
      coins: _count(json['coins']),
      stepsToday: _count(json['stepsToday']),
      tapStepsToday: _count(json['tapStepsToday']),
      minigameCoinsToday: _count(json['minigameCoinsToday']),
      minigameDay: _decodeTime(json['minigameDay']),
      stepsDay: _decodeTime(json['stepsDay']),
      owned: owned,
      ownedPacks: {
        if (json['ownedPacks'] case final List list)
          for (final id in list)
            if (id is String && packsById.containsKey(id)) id,
      },
      // Each item goes in its current slot, so an item that moved slot
      // (the skateboard became a seat) stays worn without doubling up.
      equipped: {
        for (final value in equipped.values)
          if (value is String && owned.contains(value))
            itemsById[value]!.slot: value,
      },
      stuckStickers: {
        if (json['stuckStickers'] case final List list)
          for (final id in list)
            if (id is String && owned.contains(id)) id,
      },
      // Saves from before this field knew all of that day's stickers.
      seenStickers: json['seenStickers'] is List
          ? {
              for (final id in json['seenStickers'] as List)
                if (id is String) id,
            }
          : null,
      seenNotes: json['seenNotes'] is String
          ? json['seenNotes'] as String
          : null,
      achievements: {
        if (json['achievements'] case final List list)
          for (final name in list) ?Achievement.values.asNameMap()[name],
      },
      name: json['name'] is String
          ? cleanPetName(json['name'] as String)
          : null,
      renamedAt: _decodeTime(json['renamedAt']),
      // Saves from before names: their free naming is long gone.
      freeRename: json['freeRename'] == true,
      messyAt: _decodeTime(json['messyAt']),
      leftAt: _decodeTime(json['leftAt']),
      inShelter: json['inShelter'] == true,
      foodLeft: _count(json['foodLeft']),
      care: {
        if (json['care'] case final List list)
          for (final name in list) ?Care.values.asNameMap()[name],
      },
      careDay: _decodeTime(json['careDay']),
      careDays: _count(json['careDays']),
      cameBackAt: _decodeTime(json['cameBackAt']),
      goodSince: _decodeTime(json['goodSince']),
      bestFriends: json['bestFriends'] == true,
      congaRecord: _count(json['congaRecord']),
      escapeBest: _count(json['escapeBest']),
      escapeFurthest: _count(
        json['escapeFurthest'],
      ).clamp(0, escapeStages - 1),
      escapeLaps: _count(json['escapeLaps']),
      escapeLeftRun: json['escapeLeftRun'] == true,
    );
  }

  static Map<String, dynamic> _encodeEvent(GameEvent e) => {
    'type': e.type.name,
    'at': _encodeTime(e.at),
  };

  static GameEvent? _decodeEvent(Object? json) {
    if (json is! Map) return null;
    final type = EventType.values.asNameMap()[json['type']];
    final at = _decodeTime(json['at']);
    return type == null || at == null ? null : GameEvent(type, at);
  }

  static String? _encodeTime(DateTime? t) => t?.toUtc().toIso8601String();

  static DateTime? _decodeTime(Object? json) =>
      json is String ? DateTime.tryParse(json) : null;

  static double? _level(Object? value) {
    if (value is! num || value.isNaN) return null;
    return value.toDouble().clamp(0.0, 1.0);
  }

  static int _count(Object? value) => value is int && value > 0 ? value : 0;
}
