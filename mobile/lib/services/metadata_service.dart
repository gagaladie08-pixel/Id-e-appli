import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/track.dart';

/// Lecture des métadonnées audio (100 % local, dans un isolate pour ne pas figer l'UI).
class MetadataService {
  /// Extensions prises en charge par le lecteur de tags.
  static const List<String> extensions = [
    'mp3',
    'flac',
    'm4a',
    'm4b',
    'mp4',
    'ogg',
    'oga',
    'opus',
    'wav',
    'aif',
    'aiff',
    'aifc',
    'ape',
    'webm',
    'mkv',
    'mov',
  ];

  static bool isSupported(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0) return false;
    final ext = fileName.substring(dot + 1).toLowerCase();
    return extensions.contains(ext);
  }

  /// Lit un fichier audio et renvoie une piste complète (tags + pochette enregistrée).
  static Future<Track> read(File file) async {
    final fileName = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : file.path.split(Platform.pathSeparator).last;

    final expectedSize = await _sizeOf(file);
    final id = trackId(fileName, expectedSize);
    final extension = _extensionOf(fileName);

    Map<String, dynamic> data;
    try {
      data = await compute(_parseInIsolate, file.path);
    } catch (_) {
      data = <String, dynamic>{};
    }

    final title = (data['title'] as String? ?? '').trim();
    final artist = (data['artist'] as String? ?? '').trim();

    return Track(
      id: id,
      fileName: fileName,
      fileSize: (data['fileSize'] as int?) ?? expectedSize,
      extension: extension,
      title: title.isNotEmpty ? title : _guessTitle(fileName),
      artist: artist.isNotEmpty ? artist : _guessArtist(fileName),
      albumArtist: (data['albumArtist'] as String? ?? '').trim(),
      album: (data['album'] as String? ?? '').trim(),
      genre: (data['genre'] as String? ?? '').trim(),
      year: (data['year'] as String? ?? '').trim(),
      comment: (data['comment'] as String? ?? '').trim(),
      composer: (data['composer'] as String? ?? '').trim(),
      isrc: (data['isrc'] as String? ?? '').trim(),
      trackNumber: data['trackNumber'] as int?,
      trackTotal: data['trackTotal'] as int?,
      discNumber: data['discNumber'] as int?,
      discTotal: data['discTotal'] as int?,
      durationMs: (data['durationMs'] as int?) ?? 0,
      bitrate: data['bitrate'] as int?,
      sampleRate: data['sampleRate'] as int?,
      coverPath: await _saveCover(id, data['picture'] as Uint8List?, data['pictureMime'] as String?),
      rawTags: _rawTagsFrom(data['raw']),
      addedAt: DateTime.now().millisecondsSinceEpoch,
      path: file.path,
      fromScan: false,
    );
  }

  /// Complète une piste (venant du scan automatique) avec les balises réelles
  /// du fichier : tags natifs, pochette, compositeur, ISRC, débit, etc.
  static Future<Track> enrich(Track track) async {
    final path = track.path;
    if (path == null || path.isEmpty) return track;

    final file = File(path);
    bool exists;
    try {
      exists = await file.exists();
    } catch (_) {
      exists = false;
    }
    if (!exists) return track;

    Map<String, dynamic> data;
    try {
      data = await compute(_parseInIsolate, path);
    } catch (_) {
      return track;
    }

    final rawTags = _rawTagsFrom(data['raw']);
    final parsedDuration = (data['durationMs'] as int?) ?? 0;
    final cover = await _saveCover(
      track.id,
      data['picture'] as Uint8List?,
      data['pictureMime'] as String?,
    );

    return track.copyWith(
      title: _preferString(data['title'], track.title),
      artist: _preferString(data['artist'], track.artist),
      albumArtist: _preferString(data['albumArtist'], track.albumArtist),
      album: _preferString(data['album'], track.album),
      genre: _preferString(data['genre'], track.genre),
      year: _preferString(data['year'], track.year),
      comment: _preferString(data['comment'], track.comment),
      composer: _preferString(data['composer'], track.composer),
      isrc: _preferString(data['isrc'], track.isrc),
      trackNumber: (data['trackNumber'] as int?) ?? track.trackNumber,
      trackTotal: (data['trackTotal'] as int?) ?? track.trackTotal,
      discNumber: (data['discNumber'] as int?) ?? track.discNumber,
      discTotal: (data['discTotal'] as int?) ?? track.discTotal,
      durationMs: parsedDuration > 0 ? parsedDuration : track.durationMs,
      bitrate: (data['bitrate'] as int?) ?? track.bitrate,
      sampleRate: (data['sampleRate'] as int?) ?? track.sampleRate,
      coverPath: cover ?? track.coverPath,
      rawTags: rawTags.isEmpty ? track.rawTags : rawTags,
    );
  }

  static String _preferString(Object? parsed, String fallback) {
    final value = ((parsed as String?) ?? '').trim();
    return value.isNotEmpty ? value : fallback;
  }

  /// Supprime la pochette copiée sur l'appareil.
  static Future<void> deleteCover(String? coverPath) async {
    if (coverPath == null) return;
    try {
      final file = File(coverPath);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // fichier déjà absent : rien à faire
    }
  }

  static Future<int> _sizeOf(File file) async {
    try {
      return await file.length();
    } catch (_) {
      return 0;
    }
  }

  static String _extensionOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  }

  static Future<String?> _saveCover(String id, Uint8List? bytes, String? mime) async {
    if (bytes == null || bytes.isEmpty) return null;
    try {
      final base = await getApplicationDocumentsDirectory();
      final dir = Directory('${base.path}/covers');
      if (!await dir.exists()) await dir.create(recursive: true);
      final ext = (mime ?? '').contains('png') ? 'png' : 'jpg';
      final file = File('${dir.path}/$id.$ext');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  static List<RawTag> _rawTagsFrom(Object? raw) {
    if (raw is! List) return const [];
    final tags = <RawTag>[];
    for (final item in raw) {
      if (item is Map && item['id'] != null && item['value'] != null) {
        tags.add(RawTag(item['id'].toString(), item['value'].toString()));
      }
    }
    return tags;
  }

  static String _guessTitle(String fileName) {
    final base = fileName.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
    final cleaned = base.replaceFirst(RegExp(r'^\d{1,3}[\s._-]+'), '');
    final parts = cleaned.split(RegExp(r'\s+[-–—]\s+'));
    if (parts.length >= 2) {
      return parts.sublist(1).join(' - ').trim();
    }
    return cleaned.isEmpty ? base : cleaned;
  }

  static String _guessArtist(String fileName) {
    final base = fileName.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
    final cleaned = base.replaceFirst(RegExp(r'^\d{1,3}[\s._-]+'), '');
    final parts = cleaned.split(RegExp(r'\s+[-–—]\s+'));
    if (parts.length >= 2) return parts.first.trim();
    return '';
  }

  /// Identifiant stable : même nom de fichier + même taille = même piste.
  static String idFor(String fileName, int size) => trackId(fileName, size);

  static String trackId(String fileName, int size) {
    final input = '$fileName::$size';
    var hash = 5381;
    for (final unit in input.codeUnits) {
      hash = ((hash << 5) + hash + unit) & 0x7fffffff;
    }
    return 't${hash.toRadixString(36)}-${size.toRadixString(36)}';
  }
}

/// Exécuté dans un isolate : lecture des tags puis conversion en données simples.
Map<String, dynamic> _parseInIsolate(String path) {
  final file = File(path);
  final result = <String, dynamic>{};

  int fileSize = 0;
  try {
    fileSize = file.lengthSync();
  } catch (_) {
    fileSize = 0;
  }
  result['fileSize'] = fileSize;

  List<Map<String, String>> raw = const [];

  try {
    final all = readAllMetadata(file, getImage: false);
    raw = _rawTagsOf(all);
  } catch (_) {
    raw = const [];
  }

  result['raw'] = raw;

  try {
    final meta = readMetadata(file, getImage: true);

    result['title'] = meta.title ?? '';
    result['artist'] = meta.artist ?? '';
    result['albumArtist'] = meta.albumArtist ?? '';
    result['album'] = meta.album ?? '';
    result['genre'] = meta.genres.join(', ');
    result['year'] = meta.year?.year.toString() ?? '';
    result['trackNumber'] = meta.trackNumber;
    result['trackTotal'] = meta.trackTotal;
    result['discNumber'] = meta.discNumber;
    result['discTotal'] = meta.totalDisc;
    result['durationMs'] = meta.duration?.inMilliseconds ?? 0;
    result['bitrate'] = meta.bitrate;
    result['sampleRate'] = meta.sampleRate;
    result['comment'] = _firstValue(raw, const ['COMM', 'COMMENT', 'Comment', 'ICMT']);
    result['composer'] = _firstValue(raw, const ['TCOM', 'COMPOSER', 'Composer', 'IMUS']);
    result['isrc'] = _firstValue(raw, const ['TSRC', 'ISRC']);

    if (meta.pictures.isNotEmpty) {
      final best = meta.pictures.reduce(
        (a, b) => a.bytes.length >= b.bytes.length ? a : b,
      );
      result['picture'] = best.bytes;
      result['pictureMime'] = best.mimetype;
    }
  } catch (_) {
    // Fichier illisible ou format non reconnu : on garde les infos de base.
  }

  return result;
}

String _firstValue(List<Map<String, String>> raw, List<String> ids) {
  for (final id in ids) {
    for (final tag in raw) {
      if (tag['id'] == id) {
        final value = tag['value'] ?? '';
        if (value.trim().isNotEmpty) return value;
      }
    }
  }
  return '';
}

/// Transforme les métadonnées spécifiques à un format en liste de balises « tel quel ».
List<Map<String, String>> _rawTagsOf(Object? tag) {
  final out = <Map<String, String>>[];
  final seen = <String>{};

  void add(String id, Object? value) {
    if (value == null) return;
    var text = value is DateTime ? value.year.toString() : value.toString().trim();
    if (text.isEmpty) return;
    final key = '$id\u0000$text';
    if (!seen.add(key)) return;
    out.add({'id': id, 'value': text});
  }

  void addAll(String id, List<Object?> values) {
    for (final value in values) {
      add(id, value);
    }
  }

  switch (tag) {
    case Mp3Metadata m:
      m.customMetadata.forEach((key, value) => add(key, value));
      add('TIT2', m.songName);
      add('TIT3', m.subtitle);
      add('TPE1', m.leadPerformer);
      add('TPE2', m.bandOrOrchestra);
      add('TALB', m.album);
      add('TCON', m.contentType);
      add('TCOM', m.composer);
      add('TPUB', m.publisher);
      add('TSRC', m.isrc);
      add('TBPM', m.bpm);
      add('TYER', m.year);
      add('TRCK', m.trackNumber);
      add('TPOS', m.partOfSet);
      add('TSSE', m.encoderSoftware);
      add('TCOP', m.copyrightMessage);
      add('TKEY', m.initialKey);
      add('USLT', m.lyric);
    case Mp4Metadata m:
      add('©nam', m.title);
      add('©ART', m.artist);
      add('©alb', m.album);
      add('©gen', m.genre);
      add('©day', m.year?.year);
      add('trkn', m.trackNumber);
      add('disk', m.discNumber);
      add('©lyr', m.lyrics);
      add('covr', m.picture == null ? null : 'image ${m.picture!.mimetype}');
    case VorbisMetadata m:
      addAll('TITLE', m.title);
      addAll('VERSION', m.version);
      addAll('ALBUM', m.album);
      addAll('TRACKNUMBER', m.trackNumber);
      addAll('ARTIST', m.artist);
      addAll('ALBUMARTIST', m.albumArtist);
      addAll('PERFORMER', m.performer);
      addAll('COPYRIGHT', m.copyright);
      addAll('LICENSE', m.license);
      addAll('ORGANIZATION', m.organization);
      addAll('DESCRIPTION', m.description);
      addAll('GENRE', m.genres);
      addAll('DATE', m.date);
      addAll('LOCATION', m.location);
      addAll('CONTACT', m.contact);
      addAll('ISRC', m.isrc);
      addAll('COMPOSER', m.composer);
      addAll('COMMENT', m.comment);
      addAll('LANGUAGE', m.language);
      addAll('ENCODER', m.encoder);
      addAll('PRODUCER', m.producer);
      m.unknowns.forEach((key, value) => add(key, value));
    case ApeMetadata m:
      add('Title', m.title);
      add('Artist', m.artist);
      add('Album', m.album);
      add('Album Artist', m.albumArtist);
      add('Composer', m.composer);
      add('Comment', m.comment);
      add('Lyrics', m.lyric);
      add('Copyright', m.copyright);
      add('EncodedBy', m.encodedBy);
      add('Date', m.date?.year);
      add('Track', m.trackNumber);
      add('TrackTotal', m.trackTotal);
      add('Disc', m.discNumber);
      add('DiscTotal', m.discTotal);
      addAll('Genre', m.genres);
    case RiffMetadata m:
      add('INAM', m.title);
      add('IART', m.artist);
      add('IPRD', m.album);
      add('ICRD', m.year?.year);
      add('IGNR', m.genre);
      add('ICMT', m.comment);
      add('ITRK', m.trackNumber);
      add('ISFT', m.encoder);
      add('ICOP', m.copyright);
      add('IPUB', m.publisher);
    default:
      break;
  }

  return out;
}
