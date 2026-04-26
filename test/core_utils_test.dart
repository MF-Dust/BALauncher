import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:balauncher/src/constants.dart';
import 'package:balauncher/src/models/launcher_models.dart';
import 'package:balauncher/src/services/game_service.dart';
import 'package:balauncher/src/services/launcher_api.dart';
import 'package:balauncher/src/services/manifest_service.dart';
import 'package:balauncher/src/services/proxy_service.dart';
import 'package:balauncher/src/utils/crc64.dart';
import 'package:balauncher/src/utils/formatters.dart';
import 'package:balauncher/src/utils/hash_utils.dart';
import 'package:balauncher/src/utils/path_utils.dart';
import 'package:balauncher/src/utils/version_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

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

  test('manifest stat treats rooted manifest paths as game-relative', () {
    final temp = Directory.systemTemp.createTempSync('balauncher_test_');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    File(p.join(temp.path, 'BlueArchive.exe')).writeAsBytesSync([1, 2, 3]);

    final diff = ManifestService().checkStat(const [
      ManifestFile(path: '/BlueArchive.exe', size: '3', hash: ''),
    ], temp.path);

    expect(diff.needDownload, isEmpty);
  });

  test('game service detects installed game from official manifest', () {
    final temp = Directory.systemTemp.createTempSync('balauncher_test_');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    final gameDir = Directory(
      p.join(temp.path, yostarRootName, gameDirectoryName),
    )..createSync(recursive: true);
    File(p.join(gameDir.path, 'BlueArchive.exe')).writeAsBytesSync([]);
    File(
      p.join(gameDir.path, 'xldr_BlueArchiveOnline_JP_loader_x64.exe'),
    ).writeAsBytesSync([]);

    const version = '1.68.0';
    const basis = 'prod/ZIP_TEMP/BlueArchive_JP_TEMP/game.zip';
    final manifestInfo = {'name': gameTag, 'version': version, 'basis': basis};
    const gameFile = ManifestFile(
      path: '/BlueArchive.exe',
      size: '0',
      hash: '0',
    );
    final manifest = GameManifest(
      name: gameTag,
      version: version,
      basis: basis,
      files: [
        gameFile.copyWith(
          vc: objectHashBase64(gameFile.toJson(includeVc: false)),
        ),
      ],
      vc: objectHashBase64(manifestInfo),
    );
    File(
      p.join(gameDir.path, manifestFileName),
    ).writeAsStringSync(jsonEncode(manifest.toJson()));

    final service = GameService(
      api: LauncherApi(ProxyService()),
      manifestService: ManifestService(),
    );
    final config = service.checkGame(temp.path);

    expect(config.isValid, isTrue);
    expect(config.version, version);
    expect(config.name, 'xldr_BlueArchiveOnline_JP_loader_x64');
    expect(config.params, ['BlueArchive.exe']);
  });
}
