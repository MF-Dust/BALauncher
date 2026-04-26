import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../constants.dart';
import '../models/launcher_models.dart';
import '../utils/formatters.dart';
import 'launcher_api.dart';
import 'manifest_service.dart';

class DownloadAborted implements Exception {
  const DownloadAborted();
}

class DownloadService {
  DownloadService({
    required LauncherApi api,
    required ManifestService manifestService,
  }) : _api = api,
       _manifestService = manifestService;

  final LauncherApi _api;
  final ManifestService _manifestService;
  CancelToken? _cancelToken;
  var _stopped = false;

  void stop() {
    _stopped = true;
    _cancelToken?.cancel('download stopped');
  }

  Future<bool> start({
    required String dirPath,
    required String version,
    required String basis,
    required String gameName,
    required List<String> gameParams,
    required bool repair,
    required void Function(DownloadProgress progress) onDownloadProgress,
    required void Function(InstallProgress progress) onInstallProgress,
  }) async {
    _stopped = false;
    final directory = Directory(dirPath);
    await directory.create(recursive: true);

    final cdn = await _api.requestDomain();
    var list = await _buildDownloadList(
      dirPath: dirPath,
      version: version,
      basis: basis,
      repair: repair,
      onInstallProgress: onInstallProgress,
    );

    var currentDownload = list.needDownload;
    for (var attempt = 0; attempt <= 3; attempt++) {
      if (_stopped) throw const DownloadAborted();
      await _downloadFiles(
        dirPath: dirPath,
        source: list.source,
        cdn: cdn,
        files: currentDownload,
        onProgress: onDownloadProgress,
      );
      await _manifestService.writeManifestTmp(
        dirPath: dirPath,
        version: version,
        basis: basis,
        files: list.manifestFiles,
      );
      await _manifestService.writeConfigTmp(
        dirPath: dirPath,
        version: version,
        exeName: gameName,
        params: gameParams,
      );
      await _manifestService.removeFiles(dirPath, list.needDelete);
      await _killRootExecutables(dirPath);
      onInstallProgress(
        const InstallProgress(stage: ProgressStage.checkGame, progress: -1),
      );
      final diff = await _manifestService.installDownloadedFiles(
        gamePath: dirPath,
        downloadedFiles: currentDownload,
        onProgress: (progress) => onInstallProgress(
          InstallProgress(stage: ProgressStage.checkGame, progress: progress),
        ),
      );
      if (diff.isEmpty) {
        onInstallProgress(
          const InstallProgress(stage: ProgressStage.done, progress: 100),
        );
        return true;
      }
      currentDownload = diff;
    }
    return false;
  }

  Future<_DownloadList> _buildDownloadList({
    required String dirPath,
    required String version,
    required String basis,
    required bool repair,
    required void Function(InstallProgress progress) onInstallProgress,
  }) async {
    final currentFiles = await _getCurrentManifestFiles(dirPath);
    final manifestUrl = await _api.requestManifestUrl(
      version: version,
      path: basis,
    );
    if (manifestUrl.isEmpty) throw StateError('manifest url is empty');
    final latestManifest = GameManifest.fromJson(
      await _api.requestManifest(manifestUrl),
    );
    if (repair) {
      onInstallProgress(
        const InstallProgress(stage: ProgressStage.repairCheck, progress: 0),
      );
      final hashResult = await _manifestService.checkHash(
        latestManifest.files,
        dirPath,
        onProgress: (progress) => onInstallProgress(
          InstallProgress(stage: ProgressStage.repairCheck, progress: progress),
        ),
      );
      final expected = _manifestService.diff(
        currentFiles,
        latestManifest.files,
      );
      final merged = _manifestService.merge([
        ManifestDiff(needDelete: expected.needDelete),
        ManifestDiff(needDownload: hashResult.diff),
      ]);
      return _DownloadList(
        needDownload: merged.needDownload,
        needDelete: merged.needDelete,
        manifestFiles: latestManifest.files,
        source: latestManifest.source,
      );
    }

    onInstallProgress(
      const InstallProgress(stage: ProgressStage.updateCheck, progress: 0),
    );
    final statResult = _manifestService.checkStat(
      currentFiles,
      dirPath,
      onProgress: (progress) => onInstallProgress(
        InstallProgress(stage: ProgressStage.updateCheck, progress: progress),
      ),
    );
    final expected = _manifestService.diff(currentFiles, latestManifest.files);
    final merged = _manifestService.merge([expected, statResult]);
    return _DownloadList(
      needDownload: merged.needDownload,
      needDelete: merged.needDelete,
      manifestFiles: latestManifest.files,
      source: latestManifest.source,
    );
  }

  Future<List<ManifestFile>> _getCurrentManifestFiles(String gamePath) async {
    final local = _manifestService.readManifestFile(
      p.join(gamePath, manifestFileName),
    );
    if (local.version.isEmpty || local.basis.isEmpty) return local.files;
    try {
      final url = await _api.requestManifestUrl(
        version: local.version,
        path: local.basis,
      );
      if (url.isEmpty) return local.files;
      return GameManifest.fromJson(await _api.requestManifest(url)).files;
    } catch (_) {
      return local.files;
    }
  }

  Future<void> _downloadFiles({
    required String dirPath,
    required String source,
    required CdnInfo cdn,
    required List<ManifestFile> files,
    required void Function(DownloadProgress progress) onProgress,
  }) async {
    final totalSize = files.fold<int>(0, (sum, file) => sum + file.sizeBytes);
    var downloaded = files.fold<int>(0, (sum, file) {
      final tmp = File(
        _manifestService.localFilePath(
          dirPath,
          _manifestService.tmpName(file.path),
        ),
      );
      if (!tmp.existsSync()) return sum;
      return sum + tmp.lengthSync().clamp(0, file.sizeBytes);
    });
    final watch = Stopwatch()..start();
    onProgress(_progress(downloaded, totalSize, 0));

    for (final file in files) {
      if (_stopped) throw const DownloadAborted();
      var success = false;
      Object? lastError;
      for (final domain in [
        cdn.backup,
        cdn.primary,
      ].where((item) => item.isNotEmpty)) {
        try {
          downloaded = await _downloadOne(
            dirPath: dirPath,
            source: source,
            domain: domain,
            file: file,
            alreadyDownloaded: downloaded,
            totalSize: totalSize,
            watch: watch,
            onProgress: onProgress,
          );
          success = true;
          break;
        } catch (error) {
          if (error is DownloadAborted || _stopped) rethrow;
          lastError = error;
          downloaded = beforeSafeDownloaded(dirPath, files);
        }
      }
      if (!success) {
        throw StateError('download failed for ${file.path}: $lastError');
      }
    }
    onProgress(_progress(totalSize, totalSize, watch.elapsedMilliseconds));
  }

  int beforeSafeDownloaded(String dirPath, List<ManifestFile> files) {
    return files.fold<int>(0, (sum, file) {
      final tmp = File(
        _manifestService.localFilePath(
          dirPath,
          _manifestService.tmpName(file.path),
        ),
      );
      if (!tmp.existsSync()) return sum;
      return sum + tmp.lengthSync().clamp(0, file.sizeBytes);
    });
  }

  Future<int> _downloadOne({
    required String dirPath,
    required String source,
    required String domain,
    required ManifestFile file,
    required int alreadyDownloaded,
    required int totalSize,
    required Stopwatch watch,
    required void Function(DownloadProgress progress) onProgress,
  }) async {
    final target = File(
      _manifestService.localFilePath(
        dirPath,
        _manifestService.tmpName(file.path),
      ),
    );
    await target.parent.create(recursive: true);
    var currentStart = target.existsSync() ? target.lengthSync() : 0;
    if (currentStart > file.sizeBytes) {
      await target.delete();
      currentStart = 0;
    }
    if (file.sizeBytes > 0 && currentStart >= file.sizeBytes) {
      return alreadyDownloaded;
    }

    final token = CancelToken();
    _cancelToken = token;
    final response = await _api.downloadClient.get<ResponseBody>(
      _downloadUrl(domain, source, file.path),
      options: Options(
        responseType: ResponseType.stream,
        headers: currentStart > 0 ? {'Range': 'bytes=$currentStart-'} : null,
        extra: {'download': true},
      ),
      cancelToken: token,
    );

    final sink = target.openWrite(mode: FileMode.append);
    var downloaded = alreadyDownloaded;
    try {
      await for (final chunk in response.data!.stream) {
        if (_stopped) throw const DownloadAborted();
        sink.add(chunk);
        downloaded += chunk.length;
        onProgress(_progress(downloaded, totalSize, watch.elapsedMilliseconds));
      }
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) throw const DownloadAborted();
      rethrow;
    } finally {
      await sink.flush();
      await sink.close();
    }
    return downloaded;
  }

  String _downloadUrl(String domain, String source, String relativePath) {
    final base = Uri.parse(domain);
    final sourceParts = source.split('/').where((item) => item.isNotEmpty);
    final fileParts = relativePath
        .replaceAll('\\', '/')
        .split('/')
        .where((item) => item.isNotEmpty);
    return base
        .replace(pathSegments: [...sourceParts, ...fileParts])
        .toString();
  }

  DownloadProgress _progress(int downloaded, int total, int elapsedMs) {
    final elapsedSeconds = elapsedMs <= 0 ? 0.0 : elapsedMs / 1000;
    final speedBytes = elapsedSeconds <= 0 ? 0.0 : downloaded / elapsedSeconds;
    final remaining = speedBytes <= 0 ? 0.0 : (total - downloaded) / speedBytes;
    return DownloadProgress(
      progress: total <= 0
          ? 100
          : (downloaded / total * 100).floor().clamp(0, 100),
      downloadedSize: bytesToSize(downloaded),
      totalSize: bytesToSize(total),
      speed: '${bytesToSize(speedBytes)}/S',
      remaining: secondsToReadable(remaining),
    );
  }

  Future<void> _killRootExecutables(String dirPath) async {
    final dir = Directory(dirPath);
    if (!dir.existsSync()) return;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File || p.extension(entity.path).toLowerCase() != '.exe') {
        continue;
      }
      final name = p.basename(entity.path);
      try {
        final result = await Process.run('tasklist', [
          '/FO',
          'CSV',
          '/NH',
          '/FI',
          'IMAGENAME eq $name',
        ]);
        if (result.stdout.toString().contains(name)) {
          await Process.run('taskkill', ['/IM', name, '/F', '/T']);
        }
      } catch (_) {}
    }
  }
}

class _DownloadList {
  const _DownloadList({
    required this.needDownload,
    required this.needDelete,
    required this.manifestFiles,
    required this.source,
  });

  final List<ManifestFile> needDownload;
  final List<ManifestFile> needDelete;
  final List<ManifestFile> manifestFiles;
  final String source;
}
