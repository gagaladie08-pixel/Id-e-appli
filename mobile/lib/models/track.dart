/// Une balise audio telle qu'elle est stockée dans le fichier (ex : TIT2, TITLE, ©nam).
class RawTag {
  final String id;
  final String value;

  const RawTag(this.id, this.value);

  Map<String, dynamic> toJson() => {'id': id, 'value': value};

  factory RawTag.fromJson(Map<String, dynamic> json) => RawTag(
        (json['id'] as String?) ?? '',
        (json['value'] as String?) ?? '',
      );
}

const Object _unset = Object();

/// Métadonnées d'une piste, conservées telles quelles après lecture du fichier.
class Track {
  final String id;
  final String fileName;
  final int fileSize;
  final String extension;

  /// Chemin du fichier sur l'appareil (permet d'enrichir les tags plus tard).
  final String? path;

  /// Vrai si la piste vient du scan automatique de la bibliothèque.
  final bool fromScan;

  final String title;
  final String artist;
  final String albumArtist;
  final String album;
  final String genre;
  final String year;
  final String comment;
  final String composer;
  final String isrc;

  final int? trackNumber;
  final int? trackTotal;
  final int? discNumber;
  final int? discTotal;

  final int durationMs;
  final int? bitrate;
  final int? sampleRate;

  final String? coverPath;
  final List<RawTag> rawTags;
  final int addedAt;

  const Track({
    required this.id,
    required this.fileName,
    required this.fileSize,
    required this.extension,
    required this.title,
    required this.artist,
    required this.albumArtist,
    required this.album,
    required this.genre,
    required this.year,
    required this.comment,
    required this.composer,
    required this.isrc,
    required this.trackNumber,
    required this.trackTotal,
    required this.discNumber,
    required this.discTotal,
    required this.durationMs,
    required this.bitrate,
    required this.sampleRate,
    required this.coverPath,
    required this.rawTags,
    required this.addedAt,
    this.path,
    this.fromScan = false,
  });

  String get displayTitle => title.trim().isNotEmpty ? title : fileName;

  String get displayArtist => artist.trim().isNotEmpty ? artist : 'Artiste inconnu';

  /// « 3/12 » quand la piste et le total sont connus, « 3 » sinon.
  String get trackLabel {
    if (trackNumber == null) return '';
    if (trackTotal == null) return '$trackNumber';
    return '$trackNumber/$trackTotal';
  }

  String get discLabel {
    if (discNumber == null) return '';
    if (discTotal == null) return '$discNumber';
    return '$discNumber/$discTotal';
  }

  /// Vrai quand les balises brutes ont déjà été lues dans le fichier.
  bool get isEnriched => rawTags.isNotEmpty;

  /// Texte utilisé par la recherche (tous les champs utiles, en minuscules).
  String get searchBlob => [
        title,
        artist,
        albumArtist,
        album,
        genre,
        year,
        fileName,
        composer,
        isrc,
        comment,
      ].join(' ').toLowerCase();

  Track copyWith({
    String? id,
    String? fileName,
    int? fileSize,
    String? extension,
    String? title,
    String? artist,
    String? albumArtist,
    String? album,
    String? genre,
    String? year,
    String? comment,
    String? composer,
    String? isrc,
    int? trackNumber,
    int? trackTotal,
    int? discNumber,
    int? discTotal,
    int? durationMs,
    int? bitrate,
    int? sampleRate,
    List<RawTag>? rawTags,
    int? addedAt,
    bool? fromScan,
    Object? path = _unset,
    Object? coverPath = _unset,
  }) {
    return Track(
      id: id ?? this.id,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      extension: extension ?? this.extension,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      albumArtist: albumArtist ?? this.albumArtist,
      album: album ?? this.album,
      genre: genre ?? this.genre,
      year: year ?? this.year,
      comment: comment ?? this.comment,
      composer: composer ?? this.composer,
      isrc: isrc ?? this.isrc,
      trackNumber: trackNumber ?? this.trackNumber,
      trackTotal: trackTotal ?? this.trackTotal,
      discNumber: discNumber ?? this.discNumber,
      discTotal: discTotal ?? this.discTotal,
      durationMs: durationMs ?? this.durationMs,
      bitrate: bitrate ?? this.bitrate,
      sampleRate: sampleRate ?? this.sampleRate,
      coverPath: identical(coverPath, _unset) ? this.coverPath : coverPath as String?,
      rawTags: rawTags ?? this.rawTags,
      addedAt: addedAt ?? this.addedAt,
      fromScan: fromScan ?? this.fromScan,
      path: identical(path, _unset) ? this.path : path as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'fileName': fileName,
        'fileSize': fileSize,
        'extension': extension,
        'path': path,
        'fromScan': fromScan,
        'title': title,
        'artist': artist,
        'albumArtist': albumArtist,
        'album': album,
        'genre': genre,
        'year': year,
        'comment': comment,
        'composer': composer,
        'isrc': isrc,
        'trackNumber': trackNumber,
        'trackTotal': trackTotal,
        'discNumber': discNumber,
        'discTotal': discTotal,
        'durationMs': durationMs,
        'bitrate': bitrate,
        'sampleRate': sampleRate,
        'coverPath': coverPath,
        'rawTags': rawTags.map((tag) => tag.toJson()).toList(),
        'addedAt': addedAt,
      };

  factory Track.fromJson(Map<String, dynamic> json) => Track(
        id: (json['id'] as String?) ?? '',
        fileName: (json['fileName'] as String?) ?? '',
        fileSize: (json['fileSize'] as num?)?.toInt() ?? 0,
        extension: (json['extension'] as String?) ?? '',
        path: json['path'] as String?,
        fromScan: (json['fromScan'] as bool?) ?? false,
        title: (json['title'] as String?) ?? '',
        artist: (json['artist'] as String?) ?? '',
        albumArtist: (json['albumArtist'] as String?) ?? '',
        album: (json['album'] as String?) ?? '',
        genre: (json['genre'] as String?) ?? '',
        year: (json['year'] as String?) ?? '',
        comment: (json['comment'] as String?) ?? '',
        composer: (json['composer'] as String?) ?? '',
        isrc: (json['isrc'] as String?) ?? '',
        trackNumber: (json['trackNumber'] as num?)?.toInt(),
        trackTotal: (json['trackTotal'] as num?)?.toInt(),
        discNumber: (json['discNumber'] as num?)?.toInt(),
        discTotal: (json['discTotal'] as num?)?.toInt(),
        durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
        bitrate: (json['bitrate'] as num?)?.toInt(),
        sampleRate: (json['sampleRate'] as num?)?.toInt(),
        coverPath: json['coverPath'] as String?,
        rawTags: ((json['rawTags'] as List<dynamic>?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(RawTag.fromJson)
            .toList(),
        addedAt: (json['addedAt'] as num?)?.toInt() ?? 0,
      );
}
