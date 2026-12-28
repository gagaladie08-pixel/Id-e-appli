import 'package:flutter_test/flutter_test.dart';
import 'package:sonotheque/utils/formatters.dart';

void main() {
  group('formatDuration', () {
    test('renvoie un tiret sans durée', () {
      expect(formatDuration(0), '—');
      expect(formatDuration(-10), '—');
    });

    test('minutes et secondes', () {
      expect(formatDuration(65000), '1:05');
      expect(formatDuration(187000), '3:07');
    });

    test('heures', () {
      expect(formatDuration(3725000), '1:02:05');
    });
  });

  group('formatLongDuration', () {
    test('minutes', () {
      expect(formatLongDuration(600000), '10 min');
      expect(formatLongDuration(0), '0 min');
    });

    test('heures', () {
      expect(formatLongDuration(10260000), '2 h 51 min');
    });
  });

  group('formatBytes', () {
    test('unités', () {
      expect(formatBytes(0), '—');
      expect(formatBytes(512), '512 o');
      expect(formatBytes(5400000), '5.1 Mo');
    });
  });

  group('formatBitrate et formatSampleRate', () {
    test('débit', () {
      expect(formatBitrate(null), '—');
      expect(formatBitrate(320000), '320 kbps');
    });

    test('échantillonnage', () {
      expect(formatSampleRate(null), '—');
      expect(formatSampleRate(44100), '44.1 kHz');
      expect(formatSampleRate(48000), '48 kHz');
    });
  });

  group('formatLabel', () {
    test('extensions connues', () {
      expect(formatLabel('mp3'), 'MP3');
      expect(formatLabel('.M4A'), 'M4A');
      expect(formatLabel('flac'), 'FLAC');
      expect(formatLabel('aiff'), 'AIFF');
      expect(formatLabel('wv'), 'WV');
      expect(formatLabel(''), '');
    });
  });

  group('divers', () {
    test('pluriel', () {
      expect(plural(1, 'piste'), 'piste');
      expect(plural(3, 'piste'), 'pistes');
    });

    test('horodatage', () {
      expect(dateStamp(DateTime(2026, 1, 5)), '2026-01-05');
    });
  });
}
