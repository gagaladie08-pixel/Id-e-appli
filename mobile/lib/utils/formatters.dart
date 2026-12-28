const List<String> _monthsFr = [
  'janv.',
  'févr.',
  'mars',
  'avr.',
  'mai',
  'juin',
  'juil.',
  'août',
  'sept.',
  'oct.',
  'nov.',
  'déc.',
];

/// 3:04 ou 1:02:03
String formatDuration(int milliseconds) {
  if (milliseconds <= 0) return '—';
  final total = (milliseconds / 1000).round();
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) return '$hours:${minutes.toString().padLeft(2, '0')}:$ss';
  return '$minutes:$ss';
}

/// 2 h 51 min / 42 min / 35 s
String formatLongDuration(int milliseconds) {
  if (milliseconds <= 0) return '0 min';
  final total = (milliseconds / 1000).round();
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  if (hours > 0) return '$hours h ${minutes.toString().padLeft(2, '0')} min';
  if (minutes > 0) return '$minutes min';
  return '$total s';
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '—';
  const units = ['o', 'Ko', 'Mo', 'Go'];
  var value = bytes.toDouble();
  var index = 0;
  while (value >= 1024 && index < units.length - 1) {
    value /= 1024;
    index++;
  }
  final digits = value >= 10 || index == 0 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[index]}';
}

String formatBitrate(int? bitsPerSecond) {
  if (bitsPerSecond == null || bitsPerSecond <= 0) return '—';
  return '${(bitsPerSecond / 1000).round()} kbps';
}

String formatSampleRate(int? hertz) {
  if (hertz == null || hertz <= 0) return '—';
  final khz = hertz / 1000;
  final digits = hertz % 1000 == 0 ? 0 : 1;
  return '${khz.toStringAsFixed(digits)} kHz';
}

/// Extension de fichier → libellé lisible (mp3 → MP3, m4a → M4A…).
String formatLabel(String extension) {
  final ext = extension.replaceFirst('.', '').trim().toLowerCase();
  if (ext.isEmpty) return '';
  switch (ext) {
    case 'mp3':
      return 'MP3';
    case 'm4a':
    case 'm4b':
    case 'mp4':
      return 'M4A';
    case 'flac':
      return 'FLAC';
    case 'ogg':
    case 'oga':
      return 'OGG';
    case 'opus':
      return 'OPUS';
    case 'wav':
      return 'WAV';
    case 'aif':
    case 'aiff':
      return 'AIFF';
    case 'ape':
      return 'APE';
    case 'webm':
      return 'WEBM';
    default:
      return ext.toUpperCase();
  }
}

String plural(int count, String singular, [String? pluralWord]) {
  if (count > 1) return pluralWord ?? '${singular}s';
  return singular;
}

String dateStamp(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

String humanDate(int millisecondsSinceEpoch) {
  final date = DateTime.fromMillisecondsSinceEpoch(millisecondsSinceEpoch);
  return '${date.day} ${_monthsFr[date.month - 1]} ${date.year}';
}

String humanDateTime([DateTime? now]) {
  final date = now ?? DateTime.now();
  final hours = date.hour.toString().padLeft(2, '0');
  final minutes = date.minute.toString().padLeft(2, '0');
  return '${date.day} ${_monthsFr[date.month - 1]} ${date.year} à $hours:$minutes';
}
