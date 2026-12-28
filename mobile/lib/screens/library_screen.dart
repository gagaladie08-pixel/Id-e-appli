import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../models/track.dart';
import '../services/metadata_service.dart';
import '../services/storage_service.dart';
import '../theme.dart';
import '../utils/formatters.dart';
import '../widgets/export_sheet.dart';
import '../widgets/track_tile.dart';
import 'track_detail_screen.dart';

const XTypeGroup _audioTypeGroup = XTypeGroup(
  label: 'Audio',
  extensions: MetadataService.extensions,
  mimeTypes: ['audio/*'],
  uniformTypeIdentifiers: ['public.audio'],
);

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final StorageService _storage = StorageService();
  final TextEditingController _searchController = TextEditingController();

  List<Track> _tracks = <Track>[];
  String _query = '';
  bool _loading = true;
  bool _importing = false;
  int _progressDone = 0;
  int _progressTotal = 0;

  @override
  void initState() {
    super.initState();
    _loadLibrary();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadLibrary() async {
    final tracks = await _storage.load();
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      _loading = false;
    });
  }

  List<Track> get _visible {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _tracks;
    final terms = query.split(RegExp(r'\s+'));
    return _tracks.where((track) {
      final blob = track.searchBlob;
      return terms.every(blob.contains);
    }).toList();
  }

  int get _totalDurationMs =>
      _tracks.fold<int>(0, (sum, track) => sum + track.durationMs);

  int get _totalSize => _tracks.fold<int>(0, (sum, track) => sum + track.fileSize);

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
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _addFiles() async {
    if (_importing) return;

    List<XFile> selection;
    try {
      selection = await openFiles(acceptedTypeGroups: const [_audioTypeGroup]);
    } catch (error) {
      _toast('Sélection impossible : $error', error: true);
      return;
    }

    if (selection.isEmpty) return;

    final files = selection
        .where((file) => file.path.isNotEmpty && MetadataService.isSupported(file.name))
        .toList();

    if (files.isEmpty) {
      _toast('Aucun fichier audio reconnu', error: true);
      return;
    }

    setState(() {
      _importing = true;
      _progressDone = 0;
      _progressTotal = files.length;
    });

    final existing = _tracks.map((track) => track.id).toSet();
    final added = <Track>[];
    var duplicates = 0;
    var failures = 0;

    for (var i = 0; i < files.length; i++) {
      final path = files[i].path;
      try {
        final track = await MetadataService.read(File(path));
        if (existing.contains(track.id)) {
          duplicates++;
        } else {
          existing.add(track.id);
          added.add(track);
        }
      } catch (_) {
        failures++;
      }
      if (mounted) {
        setState(() => _progressDone = i + 1);
      }
    }

    if (added.isNotEmpty) {
      final merged = <Track>[...added, ..._tracks]
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
      setState(() => _tracks = merged);
      await _storage.save(_tracks);
    }

    if (!mounted) return;
    setState(() => _importing = false);

    if (added.isEmpty && duplicates == 0) {
      _toast('Impossible de lire ces fichiers', error: true);
      return;
    }

    final parts = <String>[
      if (added.isNotEmpty)
        '${added.length} ${plural(added.length, 'piste')} ajoutée${added.length > 1 ? 's' : ''}',
      if (duplicates > 0)
        '$duplicates déjà présente${duplicates > 1 ? 's' : ''}',
      if (failures > 0) '$failures illisible${failures > 1 ? 's' : ''}',
    ];
    _toast(parts.join(' · '));
  }

  Future<void> _openDetail(Track track) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TrackDetailScreen(track: track),
      ),
    );

    if (deleted == true) {
      await MetadataService.deleteCover(track.coverPath);
      setState(() {
        _tracks = _tracks.where((item) => item.id != track.id).toList();
      });
      await _storage.save(_tracks);
      _toast('Piste retirée');
    }
  }

  Future<void> _openExport() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (_) => ExportSheet(
        tracks: _tracks,
        filtered: _visible,
        query: _query.trim(),
      ),
    );
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: const Text('Vider la bibliothèque ?'),
        content: const Text(
          'Les métadonnées enregistrées seront supprimées. Vos fichiers audio ne sont pas touchés.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Vider', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    for (final track in _tracks) {
      await MetadataService.deleteCover(track.coverPath);
    }
    setState(() => _tracks = <Track>[]);
    await _storage.save(_tracks);
    _toast('Bibliothèque vidée');
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(
              trackCount: _tracks.length,
              totalDurationMs: _totalDurationMs,
              totalSize: _totalSize,
              searchController: _searchController,
              query: _query,
              onQueryChanged: (value) => setState(() => _query = value),
              onClearQuery: () {
                _searchController.clear();
                setState(() => _query = '');
              },
            ),
            if (_importing)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accentSoft),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Analyse $_progressDone/$_progressTotal',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textDim),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _progressTotal == 0 ? null : _progressDone / _progressTotal,
                        minHeight: 4,
                        backgroundColor: AppColors.surfaceHigh,
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.accentSoft))
                  : _tracks.isEmpty
                      ? _EmptyState(onAdd: _addFiles)
                      : visible.isEmpty
                          ? _NoResult(onClear: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            })
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                              itemCount: visible.length + 1,
                              separatorBuilder: (_, __) => const SizedBox(height: 2),
                              itemBuilder: (context, index) {
                                if (index == 0) {
                                  return Padding(
                                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                                    child: Row(
                                      children: [
                                        Text(
                                          _query.isEmpty
                                              ? '${_tracks.length} ${plural(_tracks.length, 'piste')}'
                                              : '${visible.length} ${plural(visible.length, 'résultat')}',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            letterSpacing: 0.8,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textFaint,
                                          ),
                                        ),
                                        const Spacer(),
                                        TextButton(
                                          onPressed: _confirmClear,
                                          child: const Text(
                                            'Vider',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: AppColors.accentSoft,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                final track = visible[index - 1];
                                return TrackTile(
                                  track: track,
                                  onTap: () => _openDetail(track),
                                );
                              },
                            ),
            ),
            if (_tracks.isNotEmpty) _BottomBar(onAdd: _addFiles, onExport: _openExport),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.trackCount,
    required this.totalDurationMs,
    required this.totalSize,
    required this.searchController,
    required this.query,
    required this.onQueryChanged,
    required this.onClearQuery,
  });

  final int trackCount;
  final int totalDurationMs;
  final int totalSize;
  final TextEditingController searchController;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearQuery;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.accent, Color(0xFF4A2FD0)],
                  ),
                ),
                child: const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 11),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sonothèque',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Métadonnées de votre musique',
                    style: TextStyle(fontSize: 11.5, color: AppColors.textFaint),
                  ),
                ],
              ),
            ],
          ),
          if (trackCount > 0) ...[
            const SizedBox(height: 14),
            TextField(
              controller: searchController,
              onChanged: onQueryChanged,
              textInputAction: TextInputAction.search,
              style: const TextStyle(fontSize: 15),
              decoration: InputDecoration(
                hintText: 'Rechercher un titre, un artiste, un album…',
                prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.textFaint),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: onClearQuery,
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _StatCard(value: '$trackCount', label: plural(trackCount, 'piste')),
                const SizedBox(width: 8),
                _StatCard(value: formatLongDuration(totalDurationMs), label: 'durée'),
                const SizedBox(width: 8),
                _StatCard(value: formatBytes(totalSize), label: 'taille'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              label.toUpperCase(),
              style: const TextStyle(
                fontSize: 10,
                letterSpacing: 0.7,
                color: AppColors.textFaint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.onAdd, required this.onExport});

  final VoidCallback onAdd;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              flex: 10,
              child: OutlinedButton.icon(
                onPressed: onExport,
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: const Text('Exporter'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 12,
              child: FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('Ajouter'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      children: [
        Center(
          child: Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.accentFill, AppColors.tealFill],
              ),
              border: Border.all(color: AppColors.border),
            ),
            child: const Icon(Icons.library_music_rounded, size: 46, color: AppColors.accentSoft),
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Votre bibliothèque est vide',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text(
          'Ajoutez des fichiers audio : Sonothèque lit leurs métadonnées '
          '(titre, artiste, album, format…) et les conserve sur votre appareil.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.textDim),
        ),
        const SizedBox(height: 22),
        const _Step(number: 1, title: 'Choisissez vos fichiers musicaux', subtitle: 'MP3, FLAC, M4A, OGG, WAV, AIFF…'),
        const SizedBox(height: 9),
        const _Step(number: 2, title: 'Les métadonnées sont extraites', subtitle: 'Tout reste sur votre appareil, rien n’est envoyé'),
        const SizedBox(height: 9),
        const _Step(number: 3, title: 'Partagez la liste en PDF ou Excel', subtitle: 'PDF, CSV, Excel, JSON ou texte'),
        const SizedBox(height: 26),
        FilledButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Ajouter des musiques'),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.subtitle});

  final int number;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: AppColors.accentFill, shape: BoxShape.circle),
            child: Text(
              '$number',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.accentSoft),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textDim)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoResult extends StatelessWidget {
  const _NoResult({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off_rounded, size: 44, color: AppColors.textFaint),
            const SizedBox(height: 14),
            const Text('Aucun résultat', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text(
              'Essayez un autre mot-clé ou effacez la recherche.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: AppColors.textDim),
            ),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onClear, child: const Text('Effacer la recherche')),
          ],
        ),
      ),
    );
  }
}
