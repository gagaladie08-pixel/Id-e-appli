import 'package:flutter/material.dart';

import '../models/track.dart';
import '../services/export_service.dart';
import '../services/save_service.dart';
import '../theme.dart';
import '../utils/formatters.dart';

class ExportSheet extends StatefulWidget {
  const ExportSheet({
    super.key,
    required this.tracks,
    required this.filtered,
    required this.query,
  });

  final List<Track> tracks;
  final List<Track> filtered;
  final String query;

  @override
  State<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<ExportSheet> {
  ExportFormat _format = ExportFormat.pdf;
  bool _useFiltered = false;
  bool _busy = false;

  List<Track> get _selection => _useFiltered ? widget.filtered : widget.tracks;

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

  Future<void> _run({required bool share}) async {
    if (_busy || _selection.isEmpty) return;
    setState(() => _busy = true);
    try {
      if (share) {
        final file = await ExportService.buildFile(_format, _selection, query: widget.query);
        await ExportService.shareFile(file);
        return;
      }

      final bytes = await ExportService.buildBytes(_format, _selection, query: widget.query);
      final name = ExportService.buildFileName(_format);

      // Android : écrit dans Téléchargements/Sonotheque (visible dans Fichiers).
      final location = await SaveService.saveToDownloads(
        name,
        ExportService.mimeOf(_format),
        bytes,
      );
      if (location != null) {
        _toast('Enregistré dans $location');
        return;
      }

      // iOS (et repli) : dossier Documents de l'app, visible dans Fichiers.
      await ExportService.saveBytesToDocuments(name, bytes);
      _toast('Enregistré : $name — dossier « Sonothèque » de l’app Fichiers');
    } catch (_) {
      _toast('Export impossible, réessayez', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _selection.length;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Text(
                  'Exporter les métadonnées',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.textDim),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GridView.count(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: 2,
                      mainAxisSpacing: 9,
                      crossAxisSpacing: 9,
                      childAspectRatio: 2.05,
                      children: ExportFormat.values
                          .map(
                            (format) => _FormatCard(
                              format: format,
                              selected: _format == format,
                              onTap: () => setState(() => _format = format),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 14),
                    _ScopeSelector(
                      total: widget.tracks.length,
                      filtered: widget.filtered.length,
                      useFiltered: _useFiltered,
                      enabled: widget.query.isNotEmpty,
                      onChanged: (value) => setState(() => _useFiltered = value),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 15, color: AppColors.textFaint),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$count ${plural(count, 'piste')} — uniquement les métadonnées, '
                            'jamais les fichiers audio. ${_format.hint}. '
                            '« Enregistrer » place le fichier dans le dossier '
                            'Téléchargements du téléphone.',
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.5,
                              color: AppColors.textFaint,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  flex: 10,
                  child: OutlinedButton.icon(
                    onPressed: (_busy || count == 0) ? null : () => _run(share: false),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Enregistrer'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 12,
                  child: FilledButton.icon(
                    onPressed: (_busy || count == 0) ? null : () => _run(share: true),
                    icon: const Icon(Icons.ios_share_rounded, size: 18),
                    label: Text(_busy ? 'Génération…' : 'Partager'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FormatCard extends StatelessWidget {
  const _FormatCard({
    required this.format,
    required this.selected,
    required this.onTap,
  });

  final ExportFormat format;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? AppColors.accentFill : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(
                  format == ExportFormat.xlsx
                      ? Icons.table_chart_outlined
                      : Icons.insert_drive_file_outlined,
                  size: 15,
                  color: selected ? AppColors.accentSoft : AppColors.textDim,
                ),
                const SizedBox(width: 6),
                Text(
                  format.label,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              format.hint,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, height: 1.35, color: AppColors.textDim),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScopeSelector extends StatelessWidget {
  const _ScopeSelector({
    required this.total,
    required this.filtered,
    required this.useFiltered,
    required this.enabled,
    required this.onChanged,
  });

  final int total;
  final int filtered;
  final bool useFiltered;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ScopeButton(
              label: 'Toute la bibliothèque ($total)',
              active: !useFiltered,
              onTap: () => onChanged(false),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Opacity(
              opacity: enabled ? 1 : 0.4,
              child: _ScopeButton(
                label: 'Résultat ($filtered)',
                active: useFiltered,
                onTap: enabled ? () => onChanged(true) : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScopeButton extends StatelessWidget {
  const _ScopeButton({required this.label, required this.active, this.onTap});

  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? AppColors.accentFill : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : AppColors.textDim,
          ),
        ),
      ),
    );
  }
}
