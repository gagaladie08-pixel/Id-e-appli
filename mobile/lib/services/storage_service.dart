import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/track.dart';

/// Sauvegarde locale de la bibliothèque (uniquement les métadonnées, jamais l'audio).
class StorageService {
  static const String _key = 'sonotheque.tracks.v1';
  static const String _hiddenKey = 'sonotheque.hidden.v1';

  Future<List<Track>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return <Track>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Track>[];
      final tracks = decoded
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJson)
          .toList(growable: false);
      return tracks.toList()..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    } catch (_) {
      return <Track>[];
    }
  }

  Future<void> save(List<Track> tracks) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(tracks.map((track) => track.toJson()).toList());
    await prefs.setString(_key, payload);
  }

  /// Identifiants des pistes retirées volontairement : elles ne reviennent pas
  /// lors des scans suivants.
  Future<Set<String>> loadHidden() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_hiddenKey) ?? const <String>[]).toSet();
  }

  Future<void> saveHidden(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_hiddenKey, ids.toList());
  }
}
