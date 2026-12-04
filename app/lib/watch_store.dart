import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'watch_config.dart';
import 'watch_state.dart';

/// The saved list of watches. Read by both the screens and the background
/// service (uncached prefs, so each sees the other's changes).
class WatchStore {
  static SharedPreferencesAsync get _prefs => SharedPreferencesAsync();
  static const _key = 'watches';

  /// Where a watch's "already seen" dates are kept (written by Watcher).
  static String seenKeyFor(String watchId) => 'seen_open_dates:$watchId';

  // Keys from before the app supported several watches.
  static const _legacyStateKey = 'watch_state';
  static const _legacySeenKey = 'seen_open_dates';

  static Future<List<WatchConfig>> load() async {
    final raw = await _prefs.getString(_key);
    if (raw == null) return _migrateLegacy();
    return [
      for (final j in jsonDecode(raw) as List) WatchConfig.fromJson(j as Map<String, dynamic>),
    ];
  }

  static Future<WatchConfig?> find(String id) async {
    for (final w in await load()) {
      if (w.id == id) return w;
    }
    return null;
  }

  static Future<void> save(List<WatchConfig> watches) =>
      _prefs.setString(_key, jsonEncode([for (final w in watches) w.toJson()]));

  static Future<void> add(WatchConfig watch) async => save([...await load(), watch]);

  /// Replaces the watch with the same id.
  static Future<void> update(WatchConfig watch) async =>
      save([for (final w in await load()) w.id == watch.id ? watch : w]);

  /// Removes the watch and everything saved for it.
  static Future<void> remove(String id) async {
    await save([for (final w in await load()) if (w.id != id) w]);
    await _prefs.remove(WatchState.keyFor(id));
    await _prefs.remove(seenKeyFor(id));
  }

  /// First run of this version: an install that was watching Dune keeps that
  /// watch, its status and its seen dates. A fresh install starts empty.
  static Future<List<WatchConfig>> _migrateLegacy() async {
    final oldState = await _prefs.getString(_legacyStateKey);
    final oldSeen = await _prefs.getStringList(_legacySeenKey);
    final watches = <WatchConfig>[];
    if (oldState != null || oldSeen != null) {
      const dune = kDuneAtBroadway;
      if (oldState != null) await _prefs.setString(WatchState.keyFor(dune.id), oldState);
      if (oldSeen != null) await _prefs.setStringList(seenKeyFor(dune.id), oldSeen);
      await _prefs.remove(_legacyStateKey);
      await _prefs.remove(_legacySeenKey);
      watches.add(dune);
    }
    await save(watches);
    return watches;
  }

  /// A new id for a watch, unique enough for one phone.
  static String newId() => 'w${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
}
