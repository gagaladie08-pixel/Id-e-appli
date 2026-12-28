import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/track.dart';
import '../utils/formatters.dart';

enum ExportFormat { pdf, csv, xlsx, json, txt }

extension ExportFormatInfo on ExportFormat {
  String get label => switch (this) {
        ExportFormat.pdf => 'PDF',
        ExportFormat.csv => 'CSV',
        ExportFormat.xlsx => 'Excel',
        ExportFormat.json => 'JSON',
        ExportFormat.txt => 'Texte',
      };

  String get hint => switch (this) {
        ExportFormat.pdf => 'Document propre à imprimer ou partager',
        ExportFormat.csv => 'Tableau universel (Excel, Sheets…)',
        ExportFormat.xlsx => 'Classeur Excel avec 2 feuilles',
        ExportFormat.json => 'Données brutes complètes',
        ExportFormat.txt => 'Fiche lisible par piste',
      };

  String get extension => switch (this) {
        ExportFormat.pdf => 'pdf',
        ExportFormat.csv => 'csv',
        ExportFormat.xlsx => 'xlsx',
        ExportFormat.json => 'json',
        ExportFormat.txt => 'txt',
      };
}

/// Génération et partage des exports de métadonnées.
class ExportService {
  static const List<String> columns = [
    'N°',
    'Titre',
    'Artiste',
    'Album',
    'Année',
    'Durée',
    'Genre',
    'Format',
  ];

  /// Une ligne de tableau (identique en PDF, CSV et Excel).
  static List<String> rowOf(Track track, int index) {
    return [
      '${index + 1}',
      track.displayTitle,
      track.artist.isEmpty ? '—' : track.artist,
      track.album.isEmpty ? '—' : track.album,
      track.year.isEmpty ? '—' : track.year,
      formatDuration(track.durationMs),
      track.genre.isEmpty ? '—' : track.genre,
      formatLabel(track.extension),
    ];
  }

  static String buildFileName(ExportFormat format, [DateTime? now]) =>
      'sonotheque-${dateStamp(now ?? DateTime.now())}.${format.extension}';

  /// Construit le fichier dans le dossier temporaire et renvoie son chemin.
  static Future<File> buildFile(
    ExportFormat format,
    List<Track> tracks, {
    String query = '',
  }) async {
    final bytes = await buildBytes(format, tracks, query: query);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${buildFileName(format)}');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// Type MIME d'un format d'export (utilisé par le stockage natif).
  static String mimeOf(ExportFormat format) => switch (format) {
        ExportFormat.pdf => 'application/pdf',
        ExportFormat.csv => 'text/csv',
        ExportFormat.xlsx => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ExportFormat.json => 'application/json',
        ExportFormat.txt => 'text/plain',
      };

  /// Copie le fichier dans le dossier Documents de l'application.
  static Future<File> saveToDocuments(
    ExportFormat format,
    List<Track> tracks, {
    String query = '',
  }) async {
    final bytes = await buildBytes(format, tracks, query: query);
    return saveBytesToDocuments(buildFileName(format), bytes);
  }

  /// Écrit des octets déjà générés dans le dossier Documents de l'application.
  static Future<File> saveBytesToDocuments(String fileName, Uint8List bytes) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/exports');
    if (!await dir.exists()) await dir.create(recursive: true);
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<ShareResult> shareFile(File file, {Rect? origin}) {
    return SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'Sonothèque — métadonnées musicales',
        sharePositionOrigin: origin,
      ),
    );
  }

  static Future<Uint8List> buildBytes(
    ExportFormat format,
    List<Track> tracks, {
    String query = '',
  }) {
    return switch (format) {
      ExportFormat.pdf => _buildPdf(tracks, query),
      ExportFormat.csv => Future.value(Uint8List.fromList(utf8.encode(_buildCsv(tracks)))),
      ExportFormat.xlsx => Future.value(_buildXlsx(tracks)),
      ExportFormat.json => Future.value(Uint8List.fromList(utf8.encode(_buildJson(tracks, query)))),
      ExportFormat.txt => Future.value(Uint8List.fromList(utf8.encode(_buildTxt(tracks, query)))),
    };
  }

  /// Fiche texte d'une seule piste (utilisée par « Copier » et « Partager »).
  static String textFor(Track track) => _buildTxt([track], '');

  /* ------------------------------------------------------------------ */
  /* CSV                                                                */
  /* ------------------------------------------------------------------ */

  static String _csvCell(String value) {
    if (value.contains('"') || value.contains(';') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  static String _buildCsv(List<Track> tracks) {
    final buffer = StringBuffer();
    buffer.write(columns.map(_csvCell).join(';'));
    buffer.write('\r\n');
    for (var i = 0; i < tracks.length; i++) {
      buffer.write(rowOf(tracks[i], i).map(_csvCell).join(';'));
      buffer.write('\r\n');
    }
    // BOM pour qu'Excel reconnaisse l'UTF-8
    return '\uFEFF$buffer';
  }

  /* ------------------------------------------------------------------ */
  /* Excel                                                              */
  /* ------------------------------------------------------------------ */

  static Uint8List _buildXlsx(List<Track> tracks) {
    final excel = Excel.createExcel();
    final library = excel['Bibliothèque'];

    library.appendRow(columns.map<CellValue?>((value) => TextCellValue(value)).toList());
    for (var i = 0; i < tracks.length; i++) {
      library.appendRow(
        rowOf(tracks[i], i).map<CellValue?>((value) => TextCellValue(value)).toList(),
      );
    }

    final raw = excel['Tags bruts'];
    raw.appendRow([
      TextCellValue('Fichier'),
      TextCellValue('Balise'),
      TextCellValue('Valeur'),
    ]);
    for (final track in tracks) {
      for (final tag in track.rawTags) {
        raw.appendRow([
          TextCellValue(track.fileName),
          TextCellValue(tag.id),
          TextCellValue(tag.value),
        ]);
      }
    }

    // Retire la feuille vide créée par défaut
    for (final name in excel.tables.keys.toList()) {
      if (name == 'Bibliothèque' || name == 'Tags bruts') continue;
      if (excel.tables.length > 1) excel.delete(name);
    }

    final bytes = excel.encode();
    if (bytes == null) {
      throw StateError('Encodage du classeur impossible');
    }
    return Uint8List.fromList(bytes);
  }

  /* ------------------------------------------------------------------ */
  /* JSON                                                               */
  /* ------------------------------------------------------------------ */

  static String _buildJson(List<Track> tracks, String query) {
    final totalMs = tracks.fold<int>(0, (sum, track) => sum + track.durationMs);
    final payload = <String, dynamic>{
      'application': 'Sonothèque',
      'genere': DateTime.now().toIso8601String(),
      'filtre': query.isEmpty ? null : query,
      'nombreDePistes': tracks.length,
      'dureeTotaleSecondes': (totalMs / 1000).round(),
      'pistes': tracks.map((track) => track.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /* ------------------------------------------------------------------ */
  /* TXT                                                                */
  /* ------------------------------------------------------------------ */

  static String _pad(String label, String value) {
    final left = '$label :';
    return '${left.padRight(24)}$value';
  }

  static String _buildTxt(List<Track> tracks, String query) {
    final totalMs = tracks.fold<int>(0, (sum, track) => sum + track.durationMs);
    final lines = <String>[];
    final rule = '=' * 64;
    lines.add(rule);
    lines.add('  SONOTHÈQUE — MÉTADONNÉES DE LA BIBLIOTHÈQUE MUSICALE');
    lines.add(rule);
    lines.add(_pad('Généré le', humanDateTime()));
    lines.add(_pad('Nombre de pistes', '${tracks.length}'));
    lines.add(_pad('Durée totale', formatLongDuration(totalMs)));
    if (query.isNotEmpty) lines.add(_pad('Recherche', query));
    lines.add('');

    for (var i = 0; i < tracks.length; i++) {
      final track = tracks[i];
      final separator = '-' * 64;
      lines.add(separator);
      final number = '${i + 1}'.padLeft(3);
      lines.add('$number. ${track.displayTitle}');
      lines.add(separator);

      final rows = <List<String>>[
        ['Artiste', track.artist],
        ['Artiste album', track.albumArtist],
        ['Album', track.album],
        ['Piste', track.trackLabel],
        ['Disque', track.discLabel],
        ['Année', track.year],
        ['Genre', track.genre],
        ['Compositeur', track.composer],
        ['ISRC', track.isrc],
        ['Durée', formatDuration(track.durationMs)],
        ['Débit', formatBitrate(track.bitrate)],
        ['Échantillonnage', formatSampleRate(track.sampleRate)],
        ['Format', formatLabel(track.extension)],
        ['Fichier', track.fileName],
        ['Taille', formatBytes(track.fileSize)],
        ['Commentaire', track.comment],
      ];
      for (final row in rows) {
        if (row[1].trim().isNotEmpty) lines.add(_pad(row[0], row[1]));
      }

      if (track.rawTags.isNotEmpty) {
        lines.add('');
        lines.add('  Balises natives :');
        for (final tag in track.rawTags) {
          lines.add('    ${tag.id} = ${tag.value}');
        }
      }
      lines.add('');
    }

    lines.add(rule);
    lines.add('Généré avec Sonothèque');
    return lines.join('\n');
  }

  /* ------------------------------------------------------------------ */
  /* PDF                                                                */
  /* ------------------------------------------------------------------ */

  static final PdfColor _accent = PdfColor.fromInt(0xFF7C5CFF);
  static final PdfColor _ink = PdfColor.fromInt(0xFF1A1A2B);
  static final PdfColor _muted = PdfColor.fromInt(0xFF6F6B8A);
  static final PdfColor _stripe = PdfColor.fromInt(0xFFF6F5FC);
  static final PdfColor _rule = PdfColor.fromInt(0xFFE4E4EC);

  /// Les polices standard du PDF ne gèrent que le Latin-1 : on normalise.
  static String _safe(String value) {
    return value
        .replaceAll('\u2019', "'")
        .replaceAll('\u2018', "'")
        .replaceAll('\u201C', '"')
        .replaceAll('\u201D', '"')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2014', '-')
        .replaceAll('\u2026', '...')
        .replaceAll('\u00b7', '-')
        .replaceAll('\u2022', '-')
        .replaceAll(RegExp(r'[^\x09\x0A\x0D\x20-\x7E\u00A0-\u00FF]'), '?');
  }

  static Future<Uint8List> _buildPdf(List<Track> tracks, String query) async {
    final totalMs = tracks.fold<int>(0, (sum, track) => sum + track.durationMs);
    final doc = pw.Document();
    final now = DateTime.now();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 26),
        header: (context) => _pdfHeader(
          context,
          count: tracks.length,
          totalMs: totalMs,
          query: query,
          now: now,
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 6),
          child: pw.Text(
            'Sonothèque - données extraites des fichiers audio    '
            'Page ${context.pageNumber} / ${context.pagesCount}',
            style: pw.TextStyle(fontSize: 7.5, color: _muted),
          ),
        ),
        build: (context) {
          final widgets = <pw.Widget>[];
          for (var i = 0; i < tracks.length; i++) {
            widgets.add(_pdfRow(tracks[i], i));
          }
          if (tracks.isEmpty) {
            widgets.add(pw.Text('Aucune piste à exporter.', style: pw.TextStyle(color: _muted)));
          }
          widgets.add(pw.SizedBox(height: 8));
          widgets.add(
            pw.Text(
              '${tracks.length} piste(s) - ${formatLongDuration(totalMs)} de musique',
              style: pw.TextStyle(fontSize: 8, color: _muted),
            ),
          );
          return widgets;
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _pdfHeader(
    pw.Context context, {
    required int count,
    required int totalMs,
    required String query,
    required DateTime now,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF0E0E18),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'SONOTHEQUE',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 1),
                  pw.Text(
                    'Metadonnees de la bibliotheque musicale',
                    style: pw.TextStyle(color: PdfColor.fromInt(0xFFC6C2DC), fontSize: 8),
                  ),
                ],
              ),
              pw.Spacer(),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    _safe('${dateStamp(now)} - $count piste(s)'),
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 8),
                  ),
                  pw.SizedBox(height: 1),
                  pw.Text(
                    formatLongDuration(totalMs),
                    style: pw.TextStyle(color: PdfColor.fromInt(0xFFC6C2DC), fontSize: 8),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (query.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: pw.Text(
              _safe('Recherche : $query'),
              style: pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ),
        pw.SizedBox(height: 8),
        _pdfHeadRow(),
        pw.SizedBox(height: 2),
      ],
    );
  }

  static pw.Widget _pdfHeadRow() {
    final style = pw.TextStyle(
      color: PdfColors.white,
      fontSize: 8,
      fontWeight: pw.FontWeight.bold,
    );
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      decoration: pw.BoxDecoration(
        color: _accent,
        borderRadius: pw.BorderRadius.circular(3),
      ),
      child: pw.Row(
        children: [
          pw.SizedBox(width: 20, child: pw.Text('N°', textAlign: pw.TextAlign.right, style: style)),
          pw.Expanded(flex: 5, child: pw.Padding(padding: const pw.EdgeInsets.only(left: 4), child: pw.Text('Titre', style: style))),
          pw.Expanded(flex: 4, child: pw.Text('Artiste', style: style)),
          pw.Expanded(flex: 4, child: pw.Text('Album', style: style)),
          pw.SizedBox(width: 30, child: pw.Text('Année', textAlign: pw.TextAlign.center, style: style)),
          pw.SizedBox(width: 40, child: pw.Text('Durée', textAlign: pw.TextAlign.right, style: style)),
          pw.SizedBox(width: 46, child: pw.Text('Format', textAlign: pw.TextAlign.right, style: style)),
        ],
      ),
    );
  }

  static pw.Widget _pdfRow(Track track, int index) {
    final style = pw.TextStyle(fontSize: 8, color: _ink);
    final bold = pw.TextStyle(fontSize: 8, color: _ink, fontWeight: pw.FontWeight.bold);
    final dim = pw.TextStyle(fontSize: 8, color: _muted);

    final cells = <pw.Widget>[
      pw.SizedBox(
        width: 20,
        child: pw.Text('${index + 1}', textAlign: pw.TextAlign.right, style: dim),
      ),
      pw.Expanded(
        flex: 5,
        child: pw.Padding(
          padding: const pw.EdgeInsets.only(left: 4),
          child: pw.Text(_safe(track.displayTitle), style: bold),
        ),
      ),
      pw.Expanded(flex: 4, child: pw.Text(_safe(track.artist.isEmpty ? '—' : track.artist), style: style)),
      pw.Expanded(flex: 4, child: pw.Text(_safe(track.album.isEmpty ? '—' : track.album), style: style)),
      pw.SizedBox(
        width: 30,
        child: pw.Text(_safe(track.year.isEmpty ? '—' : track.year), textAlign: pw.TextAlign.center, style: style),
      ),
      pw.SizedBox(
        width: 40,
        child: pw.Text(formatDuration(track.durationMs), textAlign: pw.TextAlign.right, style: style),
      ),
      pw.SizedBox(
        width: 46,
        child: pw.Text(formatLabel(track.extension), textAlign: pw.TextAlign.right, style: dim),
      ),
    ];

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      decoration: pw.BoxDecoration(
        color: index.isOdd ? _stripe : null,
        border: pw.Border(bottom: pw.BorderSide(color: _rule, width: 0.4)),
      ),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: cells),
    );
  }
}
