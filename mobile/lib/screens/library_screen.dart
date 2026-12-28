import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../models/track.dart';
import '../services/library_scanner.dart';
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
  Set<String> _hidden = <String>{};
  String _query = '';

  bool _loading = true;
  bool _scanning = false;
  bool _enriching = false;
  bool _permissionDenied = false;
  String _phase = '';
  int _progressDone = 0;
  int _progressTotal = 0;
  int _lastIgnored = 0;

  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /* ------------------------------------------------------------------ */
  /* Démarrage : chargement puis scan automatique                        */
  /* ------------------------------------------------------------------ */

  Future<void> _boot() async {
    final tracks = await _storage.load();
    final hidden = await _storage.loadHidden();
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      _hidden = hidden;
      _loading = false;
    });
    unawaited(_scanLibrary(silent: tracks.isNotEmpty));
  }

  Future<void> _scanLibrary({bool silent = false}) async {
    if (_scanning) return;

    setState(() {
      _scanning = true;
      _permissionDenied = false;
      _phase = 'Recherche des fichiers…';
      _progressDone = 0;
      _progressTotal = 0;
    });

    final result = await DeviceLibraryScanner.scan();
    if (!mounted) return;

    if (result.permissionDenied) {
      setState(() {
        _scanning = false;
        _phase = '';
        _permissionDenied = true;
      });
      return;
    }

    if (result.error != null && result.tracks.isEmpty) {
      setState(() {
        _scanning = false;
        _phase = '';
      });
      if (!silent) _toast('Scan impossible : ${result.error}', error: true);
      return;
    }

    final previous = <String, Track>{for (final track in _tracks) track.id: track};
    final merged = <Track>[];
    var added = 0;

    for (final scanned in result.tracks) {
      if (_hidden.contains(scanned.id)) continue;
      final old = previous.remove(scanned.id);
      if (old != null) {
        merged.add(
          old.copyWith(
            fromScan: true,
            path: scanned.path,
            fileSize: scanned.fileSize,
            durationMs: old.durationMs > 0 ? old.durationMs : scanned.durationMs,
          ),
        );
      } else {
        merged.add(scanned);
        added++;
      }
    }

    // Les fichiers ajoutés manuellement restent dans la bibliothèque.
    for (final leftover in previous.values) {
      if (!leftover.fromScan) merged.add(leftover);
    }

    merged.sort(
      (a, b) => a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()),
    );

    setState(() {
      _tracks = merged;
      _scanning = false;
      _phase = '';
      _lastIgnored = result.ignoredShort;
      _progressDone = 0;
      _progressTotal = 0;
    });

    await _storage.save(_tracks);

    if (!silent) {
      final parts = <String>[
        '${merged.length} ${plural(merged.length, 'piste')}',
        if (added > 0) '$added nouvelle${added > 1 ? 's' : ''}',
        if (result.ignoredShort > 0)
          '${result.ignoredShort} de moins de 1 min 30 '
              'ignorée${result.ignoredShort > 1 ? 's' : ''}',
      ];
      _toast(parts.join(' · '));
    }

    unawaited(_enrichLibrary());
  }

  /// Lit les balises réelles (et les pochettes) des pistes pas encore enrichies.
  Future<void> _enrichLibrary() async {
    if (_enriching) return;

    final pending = _tracks
        .where((track) => !track.isEnriched && (track.path?.isNotEmpty ?? false))
        .toList();

    if (pending.isEmpty) return;

    setState(() {
      _enriching = true;
      _phase = 'Lecture des balises';
      _progressDone = 0;
      _progressTotal = pending.length;
    });

    final buffer = <String, Track>{};

    for (var i = 0; i < pending.length; i++) {
      final track = pending[i];
      try {
        final enriched = await MetadataService.enrich(track);
        buffer[track.id] = enriched;
      } catch (_) {
        // fichier illisible : on garde les infos du système
      }

      if (buffer.length >= 25 || i == pending.length - 1) {
        final dropped = <String>[];
        if (mounted) {
          setState(() {
            final map = <String, Track>{for (final item in _tracks) item.id: item};
            map.addAll(buffer);
            // Une fois la vraie durée connue, on écarte les sons trop courts.
            for (final id in buffer.keys) {
              final item = map[id];
              if (item != null && !isLongEnoughForLibrary(item.durationMs)) {
                map.remove(id);
                dropped.add(id);
              }
            }
            _tracks = map.values.toList()
              ..sort(
                (a, b) => a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()),
              );
            _hidden = {..._hidden, ...dropped};
            _lastIgnored += dropped.length;
            _progressDone = i + 1;
          });
        }
        buffer.clear();
        await _storage.save(_tracks);
        if (dropped.isNotEmpty) await _storage.saveHidden(_hidden);
      }
    }

    if (!mounted) return;
    setState(() {
      _enriching = false;
      _phase = '';
      _progressDone = 0;
      _progressTotal = 0;
    });
    await _storage.save(_tracks);
  }

  /* ------------------------------------------------------------------ */
  /* Ajout manuel (fichiers non indexés par le téléphone)                */
  /* ------------------------------------------------------------------ */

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
      _phase = 'Analyse des fichiers';
      _progressDone = 0;
      _progressTotal = files.length;
    });

    final existing = _tracks.map((track) => track.id).toSet();
    final added = <Track>[];
    var duplicates = 0;
    var tooShort = 0;
    var failures = 0;

    for (var i = 0; i < files.length; i++) {
      final path = files[i].path;
      try {
        final track = await MetadataService.read(File(path));
        if (!isLongEnoughForLibrary(track.durationMs)) {
          tooShort++;
        } else if (existing.contains(track.id)) {
          duplicates++;
        } else {
          existing.add(track.id);
          added.add(track);
        }
      } catch (_) {
        failures++;
      }
      if (mounted) setState(() => _progressDone = i + 1);
    }

    if (added.isNotEmpty) {
      final merged = <Track>[..._tracks, ...added]
        ..sort(
          (a, b) => a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()),
        );
      setState(() => _tracks = merged);
      await _storage.save(_tracks);
    }

    if (!mounted) return;
    setState(() {
      _importing = false;
      _phase = '';
      _progressDone = 0;
      _progressTotal = 0;
    });

    if (added.isEmpty && duplicates == 0 && tooShort == 0) {
      _toast('Impossible de lire ces fichiers', error: true);
      return;
    }

    final parts = <String>[
      if (added.isNotEmpty)
        '${added.length} ${plural(added.length, 'piste')} ajoutée${added.length > 1 ? 's' : ''}',
      if (duplicates > 0) '$duplicates déjà présente${duplicates > 1 ? 's' : ''}',
      if (tooShort > 0) '$tooShort de moins de 1 min 30 ignorée${tooShort > 1 ? 's' : ''}',
      if (failures > 0) '$failures illisible${failures > 1 ? 's' : ''}',
    ];
    _toast(parts.join(' · '));
  }

  /* ------------------------------------------------------------------ */
  /* Actions sur la bibliothèque                                         */
  /* ------------------------------------------------------------------ */

  Future<void> _openDetail(Track track) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => TrackDetailScreen(track: track)),
    );

    if (deleted != true) return;

    await MetadataService.deleteCover(track.coverPath);
    setState(() {
      _tracks = _tracks.where((item) => item.id != track.id).toList();
      _hidden = {..._hidden, track.id};
    });
    await _storage.save(_tracks);
    await _storage.saveHidden(_hidden);
    _toast('Piste retirée — elle ne reviendra plus automatiquement');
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
          'Les métadonnées seront supprimées et ces pistes ne seront plus ajoutées '
          'automatiquement. Vos fichiers audio ne sont pas touchés.',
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
    setState(() {
      _hidden = {..._hidden, ..._tracks.map((track) => track.id)};
      _tracks = <Track>[];
    });
    await _storage.save(_tracks);
    await _storage.saveHidden(_hidden);
    _toast('Bibliothèque vidée');
  }

  Future<void> _restoreHidden() async {
    setState(() => _hidden = <String>{});
    await _storage.saveHidden(_hidden);
    await _scanLibrary();
  }

  /* ------------------------------------------------------------------ */
  /* Utilitaires                                                         */
  /* ------------------------------------------------------------------ */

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
          duration: const Duration(seconds: 4),
        ),
      );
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

  bool get _working => _scanning || _enriching || _importing;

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
              scanning: _working,
              onQueryChanged: (value) => setState(() => _query = value),
              onClearQuery: () {
                _searchController.clear();
                setState(() => _query = '');
              },
              onScan: _working ? null : () => _scanLibrary(),
              onAddFiles: _working ? null : _addFiles,
            ),
            if (_working) _ProgressBar(
              phase: _phase,
              done: _progressDone,
              total: _progressTotal,
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.accentSoft))
                  : _permissionDenied
                      ? _PermissionCard(onAllow: () => _scanLibrary())
                      : _tracks.isEmpty
                          ? _EmptyState(
                              working: _working,
                              onScan: () => _scanLibrary(),
                              onAddFiles: _addFiles,
                              hiddenCount: _hidden.length,
                              onRestoreHidden: _restoreHidden,
                              ignoredCount: _lastIgnored,
                            )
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
            if (_tracks.isNotEmpty)
              _BottomBar(
                count: _tracks.length,
                onExport: (_scanning || _importing) ? null : _openExport,
                onScan: _working ? null : () => _scanLibrary(),
              ),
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
    required this.scanning,
    required this.onQueryChanged,
    required this.onClearQuery,
    required this.onScan,
    required this.onAddFiles,
  });

  final int trackCount;
  final int totalDurationMs;
  final int totalSize;
  final TextEditingController searchController;
  final String query;
  final bool scanning;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearQuery;
  final VoidCallback? onScan;
  final VoidCallback? onAddFiles;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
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
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sonothèque',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Scan automatique de votre musique',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textFaint),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Ajouter des fichiers',
                onPressed: onAddFiles,
                icon: const Icon(Icons.library_add_outlined, color: AppColors.textDim),
              ),
              IconButton(
                tooltip: 'Rescanner',
                onPressed: onScan,
                icon: scanning
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.accentSoft,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded, color: AppColors.textDim),
              ),
            ],
          ),
          if (trackCount > 0) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextField(
                controller: searchController,
                onChanged: onQueryChanged,
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Rechercher un titre, un artiste, un album…',
                  prefixIcon:
                      const Icon(Icons.search_rounded, size: 20, color: AppColors.textFaint),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: onClearQuery,
                        ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  _StatCard(value: '$trackCount', label: plural(trackCount, 'piste')),
                  const SizedBox(width: 8),
                  _StatCard(value: formatLongDuration(totalDurationMs), label: 'durée'),
                  const SizedBox(width: 8),
                  _StatCard(value: formatBytes(totalSize), label: 'taille'),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.phase, required this.done, required this.total});

  final String phase;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            total > 0 ? '$phase · $done/$total' : phase,
            style: const TextStyle(fontSize: 12.5, color: AppColors.textDim),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: total == 0 ? null : done / total,
              minHeight: 4,
              backgroundColor: AppColors.surfaceHigh,
              color: AppColors.accent,
            ),
          ),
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
  const _BottomBar({required this.count, required this.onExport, required this.onScan});

  final int count;
  final VoidCallback? onExport;
  final VoidCallback? onScan;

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
              flex: 13,
              child: FilledButton.icon(
                onPressed: onExport,
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                label: Text('Exporter ($count)'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 10,
              child: OutlinedButton.icon(
                onPressed: onScan,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Rescanner'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({required this.onAllow});

  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                color: AppColors.accentFill,
                border: Border.all(color: AppColors.border),
              ),
              child: const Icon(Icons.folder_shared_outlined, size: 42, color: AppColors.accentSoft),
            ),
            const SizedBox(height: 20),
            const Text(
              'Accès à votre musique',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'Sonothèque a besoin de lire la bibliothèque musicale de votre appareil '
              'pour récupérer les titres automatiquement. Aucun fichier n’est envoyé '
              'sur Internet.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.5, color: AppColors.textDim),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onAllow,
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('Autoriser l’accès'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Si la demande ne s’affiche pas : Réglages → Applications → Sonothèque → Autorisations → Musique et audio.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, height: 1.5, color: AppColors.textFaint),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.working,
    required this.onScan,
    required this.onAddFiles,
    required this.hiddenCount,
    required this.onRestoreHidden,
    required this.ignoredCount,
  });

  final bool working;
  final VoidCallback onScan;
  final VoidCallback onAddFiles;
  final int hiddenCount;
  final VoidCallback onRestoreHidden;
  final int ignoredCount;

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
        const SizedBox(height: 20),
        Text(
          working ? 'Scan en cours…' : 'Aucune musique trouvée',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          working
              ? 'Sonothèque parcourt la musique de votre appareil.'
              : 'Sonothèque lit automatiquement la bibliothèque musicale de votre appareil. '
                  'Les fichiers de moins de 1 min 30 (jingles, sons courts) sont ignorés.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.textDim),
        ),
        if (ignoredCount > 0) ...[
          const SizedBox(height: 12),
          Text(
            '$ignoredCount fichier${ignoredCount > 1 ? 's' : ''} de moins de 1 min 30 ignoré'
            '${ignoredCount > 1 ? 's' : ''}.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: AppColors.textFaint),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: working ? null : onScan,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Rescanner ma musique'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: working ? null : onAddFiles,
          icon: const Icon(Icons.audio_file_outlined, size: 18),
          label: const Text('Choisir des fichiers manuellement'),
        ),
        if (hiddenCount > 0) ...[
          const SizedBox(height: 18),
          TextButton(
            onPressed: working ? null : onRestoreHidden,
            child: Text(
              'Réafficher $hiddenCount piste${hiddenCount > 1 ? 's' : ''} masquée'
              '${hiddenCount > 1 ? 's' : ''}',
              style: const TextStyle(color: AppColors.accentSoft),
            ),
          ),
        ],
      ],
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
