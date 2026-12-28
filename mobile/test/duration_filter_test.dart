import 'package:flutter_test/flutter_test.dart';
import 'package:sonotheque/services/library_scanner.dart';

void main() {
  group('filtre de durée (1 min 30)', () {
    test('exclut les sons de moins de 90 secondes', () {
      expect(isLongEnoughForLibrary(5 * 1000), isFalse);
      expect(isLongEnoughForLibrary(89 * 1000), isFalse);
      expect(isLongEnoughForLibrary(90 * 1000 - 1), isFalse);
    });

    test('accepte 1 min 30 et au-delà', () {
      expect(isLongEnoughForLibrary(90 * 1000), isTrue);
      expect(isLongEnoughForLibrary(4 * 60 * 1000), isTrue);
      expect(isLongEnoughForLibrary(63 * 60 * 1000), isTrue);
    });

    test('accepte une durée inconnue (0)', () {
      expect(isLongEnoughForLibrary(0), isTrue);
      expect(minTrackDurationMs, 90000);
    });
  });
}
