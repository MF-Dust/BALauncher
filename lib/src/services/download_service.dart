import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../constants.dart';
import '../models/launcher_models.dart';
import '../utils/crc64.dart';
import '../utils/formatters.dart';
import 'launcher_api.dart';
import 'log_service.dart';
import 'manifest_service.dart';

class DownloadAborted implements Exception {
  const DownloadAborted();
}

class DownloadFailure implements Exception {
  const DownloadFailure(this.kind, this.message, [this.cause]);

  final LauncherErrorKind kind;
  final String message;
  final Object? cause;

  @override
  String toString() => cause == null ? message : '$message: $cause';
}

class DownloadService {
  DownloadService({
    required LauncherApi api,
    required ManifestService manifestService,
    LogService? logger,
  }) : _api = api,
       _manifestService = manifestService,
       _logger = logger;

  static const maxConcurrentDownloads = 10;

  final LauncherApi _api;
  final ManifestService _manifestService;
  final LogService? _logger;
  final _cancelTokens = <CancelToken>{};
  var _stopped = false;

  void stop() {
    _stopped = true;
    for (final token in _cancelTokens.toList()) {
      token.cancel('download stopped');
    }
    _cancelTokens.clear();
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
    try {
      await directory.create(recursive: true);
    } on FileSystemException catch (error) {
      throw _fileFailure(error, 'Failed to create the game directory');
    }

    final cdn = await _requestCdn();
    final list = await _buildDownloadList(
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
      try {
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
      } on FileSystemException catch (error) {
        throw _fileFailure(error, 'Failed to write manifest data');
      } catch (error) {
        throw DownloadFailure(
          LauncherErrorKind.system,
          'Failed to write manifest data',
          error,
        );
      }

      await _killRootExecutables(dirPath);
      onInstallProgress(
        const InstallProgress(stage: ProgressStage.checkGame, progress: -1),
      );
      final diff = await _installDownloadedFiles(
        dirPath,
        currentDownload,
        onInstallProgress,
      );
      if (diff.isEmpty) {
        onInstallProgress(
          const InstallProgress(stage: ProgressStage.done, progress: 100),
        );
        await _logger?.info('download', 'installed game version $version');
        return true;
      }
      await _logger?.warn(
        'download',
        'install verification retry ${attempt + 1}: ${diff.length} files',
      );
      currentDownload = diff;
    }
    throw const DownloadFailure(
      LauncherErrorKind.network,
      'Downloaded files failed verification after retries',
    );
  }

  Future<CdnInfo> _requestCdn() async {
    try {
      return await _api.requestDomain();
    } catch (error) {
      throw DownloadFailure(
        LauncherErrorKind.network,
        'Failed to request CDN information',
        error,
      );
    }
  }

  Future<List<ManifestFile>> _installDownloadedFiles(
    String dirPath,
    List<ManifestFile> downloadedFiles,
    void Function(InstallProgress progress) onInstallProgress,
  ) async {
    try {
      return await _manifestService.installDownloadedFiles(
        gamePath: dirPath,
        downloadedFiles: downloadedFiles,
        onProgress: (progress) => onInstallProgress(
          InstallProgress(stage: ProgressStage.checkGame, progress: progress),
        ),
      );
    } on FileSystemException catch (error) {
      throw _fileFailure(error, 'Failed to install downloaded files');
    } catch (error) {
      throw DownloadFailure(
        LauncherErrorKind.system,
        'Failed to install downloaded files',
        error,
      );
    }
  }

  Future<_DownloadList> _buildDownloadList({
    required String dirPath,
    required String version,
    required String basis,
    required bool repair,
    required void Function(InstallProgress progress) onInstallProgress,
  }) async {
    final currentFiles = await _getCurrentManifestFiles(dirPath);
    late final GameManifest latestManifest;
    try {
      final manifestUrl = await _api.requestManifestUrl(
        version: version,
        path: basis,
      );
      if (manifestUrl.isEmpty) {
        throw const DownloadFailure(
          LauncherErrorKind.manifest,
          'Manifest URL is empty',
        );
      }
      latestManifest = GameManifest.fromJson(
        await _api.requestManifest(manifestUrl),
      );
    } on DownloadFailure {
      rethrow;
    } catch (error) {
      throw DownloadFailure(
        LauncherErrorKind.manifest,
        'Failed to request the game manifest',
        error,
      );
    }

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
    final tracker = _DownloadTracker(
      dirPath: dirPath,
      files: files,
      manifestService: _manifestService,
    );
    onProgress(tracker.progress());
    if (files.isEmpty) return;

    var index = 0;
    var active = 0;
    Object? firstError;
    final completer = Completer<void>();

    void completeIfDone() {
      if (!completer.isCompleted &&
          (firstError != null || (index >= files.length && active == 0))) {
        final error = firstError;
        error == null ? completer.complete() : completer.completeError(error);
      }
    }

    void startNext() {
      if (_stopped) {
        firstError ??= const DownloadAborted();
        completeIfDone();
        return;
      }
      while (firstError == null &&
          active < maxConcurrentDownloads &&
          index < files.length) {
        final file = files[index++];
        active++;
        _downloadWithRetry(
              dirPath: dirPath,
              source: source,
              cdn: cdn,
              file: file,
              tracker: tracker,
              onProgress: onProgress,
            )
            .then((_) {
              active--;
              startNext();
              completeIfDone();
            })
            .catchError((Object error) {
              active--;
              firstError ??= error;
              stop();
              completeIfDone();
            });
      }
      completeIfDone();
    }

    startNext();
    await completer.future;
    onProgress(tracker.progress(forceComplete: true));
  }

  Future<void> _downloadWithRetry({
    required String dirPath,
    required String source,
    required CdnInfo cdn,
    required ManifestFile file,
    required _DownloadTracker tracker,
    required void Function(DownloadProgress progress) onProgress,
  }) async {
    final domains = _retryDomains(cdn).toList();
    if (domains.isEmpty) {
      throw const DownloadFailure(
        LauncherErrorKind.network,
        'No CDN domain is available',
      );
    }
    Object? lastError;
    for (final domain in domains) {
      if (_stopped) throw const DownloadAborted();
      try {
        await _downloadOne(
          dirPath: dirPath,
          source: source,
          domain: domain,
          file: file,
          tracker: tracker,
          onProgress: onProgress,
        );
        if (await _verifyTmpFile(dirPath, file)) return;
        await _deleteTmpFile(dirPath, file);
        tracker.reset(file.path, 0);
        onProgress(tracker.progress());
        lastError = 'CRC mismatch for ${file.path}';
      } on DownloadAborted {
        rethrow;
      } on DownloadFailure catch (error) {
        if (error.kind == LauncherErrorKind.noSpace ||
            error.kind == LauncherErrorKind.system) {
          rethrow;
        }
        lastError = error;
        await _logger?.warn('download', error);
      } catch (error) {
        lastError = error;
        await _logger?.warn('download', error);
      }
    }
    throw DownloadFailure(
      LauncherErrorKind.network,
      'Download failed for ${file.path}',
      lastError,
    );
  }

  Iterable<String> _retryDomains(CdnInfo cdn) sync* {
    for (var i = 0; i < 4; i++) {
      if (cdn.primary.isNotEmpty) yield cdn.primary;
    }
    for (var i = 0; i < 3; i++) {
      if (cdn.backup.isNotEmpty) yield cdn.backup;
    }
    for (var i = 0; i < 3; i++) {
      if (cdn.primary.isNotEmpty) yield cdn.primary;
    }
    if (cdn.primary.isEmpty && cdn.backup.isNotEmpty) {
      for (var i = 0; i < 10; i++) {
        yield cdn.backup;
      }
    }
  }

  Future<void> _downloadOne({
    required String dirPath,
    required String source,
    required String domain,
    required ManifestFile file,
    required _DownloadTracker tracker,
    required void Function(DownloadProgress progress) onProgress,
  }) async {
    final target = File(
      _manifestService.localFilePath(
        dirPath,
        _manifestService.tmpName(file.path),
      ),
    );
    try {
      await target.parent.create(recursive: true);
    } on FileSystemException catch (error) {
      throw _fileFailure(error, 'Failed to create download directory');
    }

    var currentStart = target.existsSync() ? target.lengthSync() : 0;
    if (currentStart > file.sizeBytes) {
      await _deleteTmpFile(dirPath, file);
      currentStart = 0;
      tracker.reset(file.path, 0);
    } else {
      tracker.reset(file.path, currentStart);
    }
    if (file.sizeBytes > 0 && currentStart >= file.sizeBytes) return;

    final token = CancelToken();
    _cancelTokens.add(token);
    late final Response<ResponseBody> response;
    try {
      response = await _api.downloadClient.get<ResponseBody>(
        _downloadUrl(domain, source, file.path),
        options: Options(
          responseType: ResponseType.stream,
          headers: currentStart > 0 ? {'Range': 'bytes=$currentStart-'} : null,
          extra: {'download': true},
        ),
        cancelToken: token,
      );
    } on DioException catch (error) {
      _cancelTokens.remove(token);
      if (CancelToken.isCancel(error)) throw const DownloadAborted();
      throw DownloadFailure(
        LauncherErrorKind.network,
        'Network request failed',
        error,
      );
    } catch (error) {
      _cancelTokens.remove(token);
      throw DownloadFailure(
        LauncherErrorKind.network,
        'Network request failed',
        error,
      );
    }

    final sink = target.openWrite(mode: FileMode.append);
    try {
      await for (final chunk in response.data!.stream) {
        if (_stopped) throw const DownloadAborted();
        sink.add(chunk);
        tracker.add(file.path, chunk.length);
        onProgress(tracker.progress());
      }
      await sink.flush();
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) throw const DownloadAborted();
      throw DownloadFailure(
        LauncherErrorKind.network,
        'Download stream failed',
        error,
      );
    } on FileSystemException catch (error) {
      throw _fileFailure(error, 'Failed to write downloaded data');
    } finally {
      _cancelTokens.remove(token);
      await sink.close();
    }
  }

  Future<bool> _verifyTmpFile(String dirPath, ManifestFile file) async {
    final target = File(
      _manifestService.localFilePath(
        dirPath,
        _manifestService.tmpName(file.path),
      ),
    );
    if (!target.existsSync()) return false;
    if (target.lengthSync() != file.sizeBytes) return false;
    if (file.hash.isEmpty) return true;
    final crc = await Crc64Ecma.file(target);
    return crc == file.hash;
  }

  Future<void> _deleteTmpFile(String dirPath, ManifestFile file) async {
    final target = File(
      _manifestService.localFilePath(
        dirPath,
        _manifestService.tmpName(file.path),
      ),
    );
    if (target.existsSync()) await target.delete();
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

  DownloadFailure _fileFailure(FileSystemException error, String message) {
    final text = '${error.message} ${error.osError?.message ?? ''}';
    final noSpace =
        error.osError?.errorCode == 112 ||
        text.toLowerCase().contains('space') ||
        text.contains('磁盘空间不足');
    return DownloadFailure(
      noSpace ? LauncherErrorKind.noSpace : LauncherErrorKind.system,
      message,
      error,
    );
  }

  Future<void> _killRootExecutables(String dirPath) async {
    if (!Platform.isWindows) return;
    final dir = Directory(dirPath);
    if (!dir.existsSync()) return;
    // Only stop processes whose executable lives under the game directory.
    // Older revisions used `taskkill /IM <name> /F /T`, which would happily
    // terminate every same-named process anywhere on the machine — risky
    // when the user has unrelated tools with overlapping exe names.
    final normalized = p.normalize(dir.absolute.path);
    final pattern = _psSingleQuote('$normalized\\*');
    final script =
        'Get-Process | Where-Object { \$_.Path -and \$_.Path -like $pattern } '
        '| ForEach-Object { Stop-Process -Id \$_.Id -Force '
        '-ErrorAction SilentlyContinue }';
    try {
      await Process.run('powershell', ['-NoProfile', '-Command', script]);
    } catch (_) {
      // Best-effort cleanup; if PowerShell is unavailable we let the
      // subsequent file-replace step surface the locked-file error.
    }
  }

  String _psSingleQuote(String value) =>
      "'${value.replaceAll("'", "''")}'";
}

class _DownloadTracker {
  _DownloadTracker({
    required this.dirPath,
    required this.files,
    required this.manifestService,
  }) : totalSize = files.fold<int>(0, (sum, file) => sum + file.sizeBytes) {
    for (final file in files) {
      final tmp = File(
        manifestService.localFilePath(
          dirPath,
          manifestService.tmpName(file.path),
        ),
      );
      final current = tmp.existsSync() ? tmp.lengthSync() : 0;
      _downloaded[file.path] = math.min(current, file.sizeBytes);
      _sizes[file.path] = file.sizeBytes;
    }
  }

  final String dirPath;
  final List<ManifestFile> files;
  final ManifestService manifestService;
  final int totalSize;
  final _downloaded = <String, int>{};
  final _sizes = <String, int>{};
  final watch = Stopwatch()..start();

  void reset(String path, int value) {
    _downloaded[path] = math.min(math.max(value, 0), _sizes[path] ?? value);
  }

  void add(String path, int bytes) {
    reset(path, (_downloaded[path] ?? 0) + bytes);
  }

  int get downloadedSize =>
      _downloaded.values.fold<int>(0, (sum, value) => sum + value);

  DownloadProgress progress({bool forceComplete = false}) {
    final downloaded = forceComplete ? totalSize : downloadedSize;
    final elapsedSeconds = watch.elapsedMilliseconds <= 0
        ? 0.0
        : watch.elapsedMilliseconds / 1000;
    final speedBytes = elapsedSeconds <= 0 ? 0.0 : downloaded / elapsedSeconds;
    final remaining = speedBytes <= 0
        ? 0.0
        : (totalSize - downloaded) / speedBytes;
    return DownloadProgress(
      progress: totalSize <= 0
          ? 100
          : (downloaded / totalSize * 100).floor().clamp(0, 100),
      downloadedSize: bytesToSize(downloaded),
      totalSize: bytesToSize(totalSize),
      speed: '${bytesToSize(speedBytes)}/S',
      remaining: secondsToReadable(remaining),
    );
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
