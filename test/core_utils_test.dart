import 'dart:convert';
import 'dart:typed_data';

import 'package:balauncher/src/models/launcher_models.dart';
import 'package:balauncher/src/services/manifest_service.dart';
import 'package:balauncher/src/utils/crc64.dart';
import 'package:balauncher/src/utils/formatters.dart';
import 'package:balauncher/src/utils/hash_utils.dart';
import 'package:balauncher/src/utils/path_utils.dart';
import 'package:balauncher/src/utils/version_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('versionCompare handles uneven semantic versions', () {
    expect(versionCompare('1.7.2', '1.7.1'), 1);
    expect(versionCompare('1.7', '1.7.0'), 0);
    expect(versionCompare('1.6.9', '1.7.0'), -1);
  });

  test('formatters match launcher display style', () {
    expect(bytesToSize(0), '0KB');
    expect(bytesToSize(1024), '1KB');
    expect(secondsToReadable(65), '1m 5s');
  });

  test('hash helpers produce stable values', () {
    expect(md5Hex('abc'), '900150983cd24fb0d6963f7d28e17f72');
    expect(
      objectHashBase64({'path': 'a', 'size': '1', 'hash': 'b'}),
      isNotEmpty,
    );
  });

  test('crc64 has a stable test vector', () {
    final bytes = Uint8List.fromList(utf8.encode('123456789'));
    expect(
      Crc64Ecma.convertBytes(bytes).toUnsigned(64).toRadixString(16),
      '2b9c7ee4e2780c8a',
    );
  });

  test('install path appends launcher suffix', () {
    expect(
      ensureGameInstallPath(r'C:\Games'),
      r'C:\Games\YostarGames\BlueArchive_JP',
    );
    expect(
      ensureGameInstallPath(r'C:\Games\YostarGames'),
      r'C:\Games\YostarGames\BlueArchive_JP',
    );
  });

  test('manifest diff marks changed, new and deleted files', () {
    final service = ManifestService();
    final oldFiles = [
      const ManifestFile(path: 'same.bin', size: '1', hash: 'a'),
      const ManifestFile(path: 'delete.bin', size: '1', hash: 'b'),
      const ManifestFile(path: 'change.bin', size: '1', hash: 'c'),
    ];
    final newFiles = [
      const ManifestFile(path: 'same.bin', size: '1', hash: 'a'),
      const ManifestFile(path: 'change.bin', size: '1', hash: 'd'),
      const ManifestFile(path: 'new.bin', size: '1', hash: 'e'),
    ];
    final diff = service.diff(oldFiles, newFiles);
    expect(diff.needDelete.map((file) => file.path), ['delete.bin']);
    expect(diff.needDownload.map((file) => file.path), [
      'change.bin',
      'new.bin',
    ]);
  });
}
