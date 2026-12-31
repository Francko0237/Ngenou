import 'package:flutter_test/flutter_test.dart';
import 'package:ngenou/core/services/in_app_updater_service.dart';

void main() {
  group('InAppUpdaterService size helpers', () {
    test('formatBytes formats KB and MB cleanly', () {
      expect(InAppUpdaterService.formatBytes(0), '0 KB');
      expect(InAppUpdaterService.formatBytes(512 * 1024), '512 KB');
      expect(
        InAppUpdaterService.formatBytes((43.7 * 1024 * 1024).round()),
        '43.7 MB',
      );
    });

    test('parseSizeLabelToBytes handles bare numbers, MB, Mo, comma decimals', () {
      const mb = 1024 * 1024;
      expect(InAppUpdaterService.parseSizeLabelToBytes('43.7'), (43.7 * mb).round());
      expect(InAppUpdaterService.parseSizeLabelToBytes('24,2 Mo'), (24.2 * mb).round());
      expect(InAppUpdaterService.parseSizeLabelToBytes('25.2 MB'), (25.2 * mb).round());
      expect(InAppUpdaterService.parseSizeLabelToBytes(''), 0);
      expect(InAppUpdaterService.parseSizeLabelToBytes(null), 0);
    });
  });

  group('InAppUpdaterService URLs & integrity checks', () {
    test('buildCandidateDownloadUrls adds GitHub fallback for R2 primary', () {
      final urls = InAppUpdaterService.buildCandidateDownloadUrls(
        primaryUrl: 'https://dl.ngenou.top/android/Ngenou-2.3.0.apk',
        platform: 'android',
        versionName: '2.3.0',
      );
      expect(urls.length, 2);
      expect(urls[0], 'https://dl.ngenou.top/android/Ngenou-2.3.0.apk');
      expect(
        urls[1],
        'https://github.com/Francko0237/Ngenou_Web/releases/download/android/Ngenou-2.3.0.apk',
      );
    });

    test('validateMagicBytes accepts valid binaries and rejects HTML error pages', () {
      expect(InAppUpdaterService.validateMagicBytes([0x50, 0x4B, 0x03, 0x04], 'android'), isTrue);
      expect(InAppUpdaterService.validateMagicBytes([0x4D, 0x5A, 0x90, 0x00], 'windows'), isTrue);
      expect(InAppUpdaterService.validateMagicBytes([0x7F, 0x45, 0x4C, 0x46], 'linux'), isTrue);

      // HTML page "<!DO"
      expect(InAppUpdaterService.validateMagicBytes([0x3C, 0x21, 0x44, 0x4F], 'android'), isFalse);
      expect(InAppUpdaterService.validateMagicBytes([0x3C, 0x21, 0x44, 0x4F], 'windows'), isFalse);
      expect(InAppUpdaterService.validateMagicBytes([0x3C, 0x21, 0x44, 0x4F], 'linux'), isFalse);
    });

    test('verifySha256 skips when empty and matches case-insensitively when set', () {
      expect(InAppUpdaterService.verifySha256('abc123', null), isTrue);
      expect(InAppUpdaterService.verifySha256('abc123', ''), isTrue);
      expect(InAppUpdaterService.verifySha256('ABCDEF', 'abcdef'), isTrue);
      expect(InAppUpdaterService.verifySha256('abcdef', '123456'), isFalse);
    });
  });
}
