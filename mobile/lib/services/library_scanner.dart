import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';

import '../models/track.dart';
import 'metadata_service.dart';

/// Durée minimale retenue : 1 min 30 (les jingles, sons courts et notifications
/// sont ignorés automatiquement).
const int minTrackDurationMs = 90 * 1000;

/// Règle de la bibliothèque : une piste est retenue si sa durée dépasse
/// 1 min 30 (une durée inconnue — 0 — est acceptée, la lecture des balises
/// tranchera ensuite).
bool isLongEnoughForLibrary(int durationMs) =>
    durationMs <= 0 || durationMs >= minTrackDurationMs;

class DeviceScanResult {
  final List<Track> tracks;
  final int totalFound;
  final int ignoredShort;
  final bool permissionDenied;
  final String? error;

  const DeviceScanResult({
    this.tracks = const <Track>[],
    this.totalFound = 0,
    this.ignoredShort = 0,
    this.permissionDenied = false,
    this.error,
  });

  int get kept => tracks.length;
}

/// Parcourt la bibliothèque musicale de l'appareil (MediaStore sur Android,
/// bibliothèque Musique sur iOS) sans demander à l'utilisateur de choisir
/// fichier par fichier.
class DeviceLibraryScanner {
  static final OnAudioQuery _query = OnAudioQuery();

  static bool get isSupportedPlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Vrai si l'autorisation d'accès à la musique est déjà accordée.
  static Future<bool> hasPermission() async {
    if (!isSupportedPlatform) return true;
    try {
      return await _query.permissionsStatus();
    } catch (_) {
      return false;
    }
  }

  /// Demande l'autorisation (boîte de dialogue système) et renvoie la réponse.
  static Future<bool> requestPermission() async {
    if (!isSupportedPlatform) return true;
    try {
      return await _query.permissionsRequest();
    } catch (_) {
      return false;
    }
  }

  /// Scanne la bibliothèque et renvoie les pistes de plus de 1 min 30.
  static Future<DeviceScanResult> scan({bool askPermission = true}) async {
    try {
      if (isSupportedPlatform) {
        var granted = await _query.permissionsStatus();
        if (!granted && askPermission) {
          granted = await _query.permissionsRequest();
        }
        if (!granted) {
          return const DeviceScanResult(permissionDenied: true);
        }
      }

      final songs = await _query.querySongs(
        sortType: SongSortType.TITLE,
        orderType: OrderType.ASC_OR_SMALLER,
        uriType: UriType.EXTERNAL,
        ignoreCase: true,
      );

      final tracks = <Track>[];
      var ignored = 0;
      final now = DateTime.now().millisecondsSinceEpoch;

      for (final song in songs) {
        try {
          final duration = song.duration ?? 0;
          // Durée inconnue (0) : on garde la piste, la lecture des balises
          // tranchera plus tard.
          if (!isLongEnoughForLibrary(duration)) {
            ignored++;
            continue;
          }

          final fileName = _fileNameOf(song);
          if (fileName.isEmpty) continue;

          final size = song.size;
          tracks.add(
            Track(
              id: MetadataService.idFor(fileName, size),
              fileName: fileName,
              fileSize: size,
              extension: _extensionOf(fileName, song.fileExtension),
              path: song.data,
              fromScan: true,
              title: _clean(song.title),
              artist: _clean(song.artist),
              albumArtist: '',
              album: _clean(song.album),
              genre: _clean(song.genre),
              year: '',
              comment: '',
              composer: _clean(song.composer),
              isrc: '',
              trackNumber: song.track,
              trackTotal: null,
              discNumber: null,
              discTotal: null,
              durationMs: duration,
              bitrate: null,
              sampleRate: null,
              coverPath: null,
              rawTags: const <RawTag>[],
              addedAt: now,
            ),
          );
        } catch (_) {
          // entrée illisible dans MediaStore : on passe à la suivante
        }
      }

      tracks.sort((a, b) => a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()));

      return DeviceScanResult(
        tracks: tracks,
        totalFound: songs.length,
        ignoredShort: ignored,
      );
    } catch (error) {
      return DeviceScanResult(error: error.toString());
    }
  }

  /// MediaStore renvoie parfois « <unknown> » : on le traite comme vide pour
  /// laisser l'app afficher « Artiste inconnu » ou le nom du fichier.
  static String _clean(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return '';
    final lower = text.toLowerCase();
    if (lower == '<unknown>' || lower == 'unknown') return '';
    return text;
  }

  static String _fileNameOf(SongModel song) {
    final display = song.displayName.trim();
    if (display.isNotEmpty) return display;
    final data = song.data;
    final separator = data.lastIndexOf('/');
    return separator >= 0 ? data.substring(separator + 1) : data;
  }

  static String _extensionOf(String fileName, String fallback) {
    final dot = fileName.lastIndexOf('.');
    if (dot >= 0 && dot < fileName.length - 1) {
      return fileName.substring(dot + 1).toLowerCase();
    }
    return fallback.toLowerCase();
  }
}
