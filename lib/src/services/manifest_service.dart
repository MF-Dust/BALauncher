import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../constants.dart';
import '../models/launcher_models.dart';
import '../utils/crc64.dart';
import '../utils/hash_utils.dart';

class ManifestDiff {
  const ManifestDiff({
    this.needDownload = const [],
    this.needDelete = const [],
  });

  final List<ManifestFile> needDownload;
  final List<ManifestFile> needDelete;
}

class HashCheckResult {
  const HashCheckResult({this.diff = const [], this.same = const []});

  final List<ManifestFile> diff;
  final List<ManifestFile> same;
}

class ManifestService {
  String tmpName(String name) => '$name.tmp';
  String originName(String tmpName) =>
      tmpName.replaceFirst(RegExp(r'\.tmp$'), '');

  String localFilePath(String dirPath, String manifestPath) {
    final parts = manifestPath
        .replaceAll('\\', '/')
        .split('/')
        .where((part) => part.isNotEmpty)
        .toList();
    return p.joinAll([dirPath, ...parts]);
  }

  GameManifest readManifestFile(String manifestPath) {
    final file = File(manifestPath);
    if (!file.existsSync()) return GameManifest.empty();
    try {
      final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final result = GameManifest.fromJson(data);
      final infoHash = objectHashBase64({
        'name': result.name,
        'version': result.version,
        'basis': result.basis,
      });
      final infoValid = result.vc == infoHash;
      final validFiles = result.files.where((fileItem) {
        final check = objectHashBase64(fileItem.toJson(includeVc: false));
        return fileItem.vc == check;
      }).toList();
      if (!infoValid) {
        return GameManifest.empty();
      }
      return GameManifest(
        name: result.name,
        version: result.version,
        basis: result.basis,
        files: validFiles,
        vc: result.vc,
      );
    } catch (_) {
      return GameManifest.empty();
    }
  }

  GameConfig readGameConfigFile(String configPath) {
    final file = File(configPath);
    if (!file.existsSync()) return GameConfig.empty();
    try {
      final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final config = GameConfig.fromJson(data);
      final expected = objectHashBase64(config.toJson(includeVc: false));
      if (config.vc != expected) {
        file.deleteSync();
        return GameConfig.empty();
      }
      return config;
    } catch (_) {
      return GameConfig.empty();
    }
  }

  Future<void> writeManifestTmp({
    required String dirPath,
    required String version,
    required String basis,
    required List<ManifestFile> files,
  }) async {
    final checkedFiles = files.map((fileItem) {
      final vc = objectHashBase64(fileItem.toJson(includeVc: false));
      return fileItem.copyWith(vc: vc);
    }).toList();
    final info = {'name': gameTag, 'version': version, 'basis': basis};
    final manifest = GameManifest(
      name: gameTag,
      version: version,
      basis: basis,
      files: checkedFiles,
      vc: objectHashBase64(info),
    );
    await _writeJsonAtomically(
      p.join(dirPath, tmpName(manifestFileName)),
      manifest.toJson(),
      tempSuffix: '.writing',
    );
  }

  Future<void> writeConfigTmp({
    required String dirPath,
    required String version,
    required String exeName,
    required List<String> params,
  }) async {
    final config = GameConfig(
      tag: gameTag,
      version: version,
      name: exeName,
      params: params,
    );
    await _writeJsonAtomically(
      p.join(dirPath, tmpName(gameConfigFileName)),
      config
          .copyWith(vc: objectHashBase64(config.toJson(includeVc: false)))
          .toJson(),
      tempSuffix: '.writing',
    );
  }

  Future<void> _writeJsonAtomically(
    String path,
    Map<String, dynamic> data, {
    required String tempSuffix,
  }) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    final tmp = File('$path$tempSuffix');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    if (await file.exists()) await file.delete();
    await tmp.rename(path);
  }

  ManifestDiff diff(List<ManifestFile> oldList, List<ManifestFile> newList) {
    final needDownload = <String, ManifestFile>{};
    final needDelete = <String, ManifestFile>{};
    for (final fileItem in newList) {
      needDownload[fileItem.path] = fileItem;
    }
    for (final fileItem in oldList) {
      final newItem = needDownload[fileItem.path];
      if (newItem == null) {
        needDelete[fileItem.path] = fileItem;
      } else if (newItem.hash == fileItem.hash) {
        needDownload.remove(fileItem.path);
      }
    }
    return ManifestDiff(
      needDownload: needDownload.values.toList(),
      needDelete: needDelete.values.toList(),
    );
  }

  ManifestDiff merge(List<ManifestDiff> diffs) {
    final processed = <String>{};
    final needDelete = <ManifestFile>[];
    final needDownload = <ManifestFile>[];
    for (final diff in diffs) {
      for (final fileItem in diff.needDelete) {
        if (processed.add(fileItem.path)) needDelete.add(fileItem);
      }
      for (final fileItem in diff.needDownload) {
        if (processed.add(fileItem.path)) needDownload.add(fileItem);
      }
    }
    return ManifestDiff(needDownload: needDownload, needDelete: needDelete);
  }

  ManifestDiff checkStat(
    List<ManifestFile> fileList,
    String gamePath, {
    void Function(double progress)? onProgress,
  }) {
    final diff = <ManifestFile>[];
    for (var i = 0; i < fileList.length; i++) {
      final fileItem = fileList[i];
      final stat = File(localFilePath(gamePath, fileItem.path)).statSync();
      if (stat.type == FileSystemEntityType.notFound ||
          stat.size != fileItem.sizeBytes) {
        diff.add(fileItem);
      }
      if (fileList.isNotEmpty) {
        onProgress?.call((i + 1) / fileList.length * 100);
      }
    }
    return ManifestDiff(needDownload: diff);
  }

  Future<HashCheckResult> checkHash(
    List<ManifestFile> fileList,
    String gamePath, {
    void Function(double progress)? onProgress,
  }) async {
    final diff = <ManifestFile>[];
    final same = <ManifestFile>[];
    var totalRate = 0.0;
    for (final fileItem in fileList) {
      final file = File(localFilePath(gamePath, fileItem.path));
      if (!file.existsSync()) {
        diff.add(fileItem);
        continue;
      }
      var currentRate = 0.0;
      try {
        final crc = await Crc64Ecma.file(
          file,
          onProgress: (progress) {
            totalRate = totalRate - currentRate + progress;
            currentRate = progress;
            if (fileList.isNotEmpty) {
              onProgress?.call(totalRate / fileList.length);
            }
          },
        );
        if (crc == fileItem.hash) {
          same.add(fileItem);
        } else {
          diff.add(fileItem);
        }
      } catch (_) {
        diff.add(fileItem);
      }
    }
    return HashCheckResult(diff: diff, same: same);
  }

  Future<List<ManifestFile>> installDownloadedFiles({
    required String gamePath,
    required List<ManifestFile> downloadedFiles,
    void Function(double progress)? onProgress,
  }) async {
    final manifestPath = p.join(gamePath, tmpName(manifestFileName));
    final configPath = p.join(gamePath, tmpName(gameConfigFileName));
    final localManifest = readManifestFile(manifestPath);
    final downloadedPaths = downloadedFiles.map((item) => item.path).toSet();
    final list = localManifest.files.map((fileItem) {
      if (downloadedPaths.contains(fileItem.path)) {
        return ManifestFile(
          path: tmpName(fileItem.path),
          size: fileItem.size,
          hash: fileItem.hash,
          vc: fileItem.vc,
        );
      }
      return fileItem;
    }).toList();
    final result = await checkHash(list, gamePath, onProgress: onProgress);
    for (final fileItem in result.diff) {
      final file = File(localFilePath(gamePath, fileItem.path));
      if (file.existsSync()) file.deleteSync();
    }
    for (final fileItem in result.same) {
      final file = File(localFilePath(gamePath, fileItem.path));
      final target = File(originName(file.path));
      if (file.existsSync()) {
        if (target.existsSync()) target.deleteSync();
        await file.rename(target.path);
      }
    }
    if (result.diff.isEmpty) {
      final manifestFile = File(manifestPath);
      if (manifestFile.existsSync()) {
        final target = File(originName(manifestPath));
        if (target.existsSync()) target.deleteSync();
        await manifestFile.rename(target.path);
      }
      final configFile = File(configPath);
      if (configFile.existsSync()) {
        final target = File(originName(configPath));
        if (target.existsSync()) target.deleteSync();
        await configFile.rename(target.path);
      }
    }
    return result.diff
        .map(
          (item) => ManifestFile(
            path: originName(item.path),
            size: item.size,
            hash: item.hash,
            vc: item.vc,
          ),
        )
        .toList();
  }

  Future<void> removeFiles(
    String dir,
    List<ManifestFile> deleteList, {
    void Function(double progress)? onProgress,
  }) async {
    for (var i = 0; i < deleteList.length; i++) {
      final target = File(localFilePath(dir, deleteList[i].path));
      if (target.existsSync()) {
        await target.delete();
      }
      if (deleteList.isNotEmpty) {
        onProgress?.call((i + 1) / deleteList.length * 100);
      }
    }
  }
}
