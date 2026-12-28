import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/track.dart';
import '../services/export_service.dart';
import '../theme.dart';
import '../utils/formatters.dart';

class TrackDetailScreen extends StatefulWidget {
  const TrackDetailScreen({super.key, required this.track});

  final Track track;

  @override
  State<TrackDetailScreen> createState() => _TrackDetailScreenState();
}

class _TrackDetailScreenState extends State<TrackDetailScreen> {
  bool _showRaw = false;
  bool _busy = false;

  Track get track => widget.track;

  void _toast(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
                size: 18,
                color: error ? AppColors.danger : AppColors.teal,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      );
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: ExportService.textFor(track)));
    _toast('Métadonnées copiées');
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final dir = await Directory.systemTemp.createTemp('sonotheque_');
      final safeName = track.displayTitle
          .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '-')
          .replaceAll(RegExp(r'^-+|-+$'), '');
      final file = File('${dir.path}/${safeName.isEmpty ? 'piste' : safeName}-metadonnees.txt');
      await file.writeAsString(ExportService.textFor(track));
      await ExportService.shareFile(file);
    } catch (error) {
      _toast('Partage impossible', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: const Text('Retirer cette piste ?'),
        content: Text(
          '« ${track.displayTitle} » sera retirée de la bibliothèque. '
          'Le fichier audio n’est pas supprimé.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Retirer', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final common = <List<String>>[
      ['Titre', track.title],
      ['Artiste', track.artist],
      ['Artiste album', track.albumArtist],
      ['Album', track.album],
      ['Piste', track.trackLabel],
      ['Disque', track.discLabel],
      ['Année', track.year],
      ['Genre', track.genre],
      ['Compositeur', track.composer],
      ['ISRC', track.isrc],
      ['Commentaire', track.comment],
    ].where((row) => (row[1]).trim().isNotEmpty).toList();

    final audio = <List<String>>[
      ['Durée', formatDuration(track.durationMs)],
      ['Format', formatLabel(track.extension)],
      ['Débit', formatBitrate(track.bitrate)],
      ['Échantillonnage', formatSampleRate(track.sampleRate)],
    ].where((row) => row[1] != '—' && row[1].trim().isNotEmpty).toList();

    final file = <List<String>>[
      ['Nom du fichier', track.fileName],
      ['Taille', formatBytes(track.fileSize)],
      ['Ajouté le', humanDate(track.addedAt)],
      ['Balises brutes', '${track.rawTags.length}'],
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Détail de la piste'),
        actions: [
          IconButton(
            tooltip: 'Retirer',
            onPressed: _delete,
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.textDim),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        children: [
          _Hero(track: track),
          const _SectionTitle('Métadonnées'),
          _MetaCard(rows: common, emptyLabel: 'Aucune métadonnée commune trouvée'),
          const _SectionTitle('Audio'),
          _MetaCard(rows: audio, emptyLabel: 'Informations audio indisponibles'),
          const _SectionTitle('Fichier'),
          _MetaCard(rows: file),
          const SizedBox(height: 18),
          _RawToggle(
            expanded: _showRaw,
            count: track.rawTags.length,
            onTap: () => setState(() => _showRaw = !_showRaw),
          ),
          if (_showRaw) ...[
            const SizedBox(height: 10),
            _RawList(tags: track.rawTags),
          ],
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        decoration: const BoxDecoration(
          color: AppColors.background,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _copy,
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('Copier'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 12,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _share,
                  icon: const Icon(Icons.ios_share_rounded, size: 17),
                  label: Text(_busy ? 'Préparation…' : 'Partager'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    Widget cover;
    if (track.coverPath != null) {
      cover = Image.file(
        File(track.coverPath!),
        width: 92,
        height: 92,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => const _CoverPlaceholder(),
      );
    } else {
      cover = const _CoverPlaceholder();
    }

    final chips = <String>[
      formatLabel(track.extension),
      if (track.durationMs > 0) formatDuration(track.durationMs),
      if (track.year.isNotEmpty) track.year,
      if (track.genre.isNotEmpty) track.genre,
    ].where((chip) => chip.isNotEmpty).toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(16), child: cover),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.displayTitle,
                  style: const TextStyle(fontSize: 18, height: 1.25, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 5),
                Text(
                  track.displayArtist,
                  style: const TextStyle(fontSize: 13.5, color: AppColors.textDim),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: chips
                      .map(
                        (chip) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceHigh,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            chip,
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.textDim),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 92,
      height: 92,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A2148), Color(0xFF131222)],
        ),
        border: Border.all(color: AppColors.border),
      ),
      child: const Icon(Icons.music_note_rounded, size: 34, color: AppColors.textFaint),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          letterSpacing: 1,
          fontWeight: FontWeight.w700,
          color: AppColors.textFaint,
        ),
      ),
    );
  }
}

class _MetaCard extends StatelessWidget {
  const _MetaCard({required this.rows, this.emptyLabel});

  final List<List<String>> rows;
  final String? emptyLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  emptyLabel ?? 'Non renseigné',
                  style: const TextStyle(fontSize: 13, color: AppColors.textDim),
                ),
              ),
            ),
          for (var i = 0; i < rows.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(
                border: i == rows.length - 1
                    ? null
                    : const Border(bottom: BorderSide(color: AppColors.border, width: 0.6)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 118,
                    child: Text(
                      rows[i][0],
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textFaint),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      rows[i][1],
                      style: const TextStyle(fontSize: 13, color: AppColors.text),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RawToggle extends StatelessWidget {
  const _RawToggle({
    required this.expanded,
    required this.count,
    required this.onTap,
  });

  final bool expanded;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Icon(Icons.graphic_eq_rounded, size: 18, color: AppColors.accentSoft),
            const SizedBox(width: 10),
            Text(
              'Balises brutes ($count)',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            AnimatedRotation(
              turns: expanded ? 0.25 : 0,
              duration: const Duration(milliseconds: 180),
              child: const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textFaint),
            ),
          ],
        ),
      ),
    );
  }
}

class _RawList extends StatelessWidget {
  const _RawList({required this.tags});

  final List<RawTag> tags;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0A0A12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: tags.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              child: Text(
                'Aucune balise native détectée dans ce fichier.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textDim),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < tags.length; i++)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      border: i == tags.length - 1
                          ? null
                          : const Border(bottom: BorderSide(color: AppColors.border, width: 0.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tags[i].id,
                          style: const TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 0.2,
                            color: AppColors.accentSoft,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tags[i].value,
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textDim),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
