import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../constants.dart';
import '../models/launcher_models.dart';
import '../utils/formatters.dart';
import 'host_platform.dart';
import 'process_service.dart';

class ProtonAborted implements Exception {
  const ProtonAborted();
}

class ProtonFailure implements Exception {
  const ProtonFailure(this.kind, this.message, [this.cause]);

  final LauncherErrorKind kind;
  final String message;
  final Object? cause;

  @override
  String toString() => cause == null ? message : '$message: $cause';
}

class UmuStatus {
  const UmuStatus({required this.available, this.path = 'umu-run'});

  final bool available;
  final String path;
}

class ProtonService {
  ProtonService({
    Dio? client,
    HostPlatform platform = const HostPlatform(),
    ProcessService process = const ProcessService(),
    Directory? rootDirectory,
  }) : _client = client ?? Dio(),
       _platform = platform,
       _process = process,
       _rootDirectory = rootDirectory;

  static const _markerFileName = '.balauncher-proton.json';
  static const _geReleasesUrl =
      'https://api.github.com/repos/GloriousEggroll/proton-ge-custom/releases?per_page=20';
  static const _dwReleasesUrl =
      'https://dawn.wine/api/v1/repos/dawn-winery/dwproton/releases?limit=20';

  final Dio _client;
  final HostPlatform _platform;
  final ProcessService _process;
  final Directory? _rootDirectory;
  CancelToken? _cancelToken;
  Process? _extractProcess;
  var _stopped = false;

  bool get supported => _platform.isLinux;

  Future<String?> chooseDirectory(String currentPath) {
    return FilePicker.getDirectoryPath(
      initialDirectory: currentPath.isEmpty ? null : currentPath,
    );
  }

  Future<String> defaultPrefixPath() async {
    final root = await _supportDirectory();
    return p.join(root.path, 'prefixes', gameDirectoryName);
  }

  Future<String> protonInstallRootPath() async {
    final root = await _supportDirectory();
    return p.join(root.path, 'proton');
  }

  Future<List<ProtonRelease>> fetchReleases(ProtonProvider provider) async {
    if (provider == ProtonProvider.local) return const [];
    final response = await _client.get<dynamic>(
      provider == ProtonProvider.dwproton ? _dwReleasesUrl : _geReleasesUrl,
      options: Options(headers: {'User-Agent': 'BALauncher'}),
    );
    return parseProtonReleases(provider, response.data);
  }

  Future<List<ProtonInstall>> installedProtons() async {
    final root = Directory(await protonInstallRootPath());
    if (!root.existsSync()) return const [];
    final installs = <ProtonInstall>[];
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final marker = File(p.join(entity.path, _markerFileName));
      if (marker.existsSync()) {
        try {
          installs.add(
            ProtonInstall.fromJson(
              jsonDecode(await marker.readAsString()) as Map<String, dynamic>,
              entity.path,
            ),
          );
          continue;
        } catch (_) {}
      }
      if (isValidProtonPath(entity.path)) {
        installs.add(
          ProtonInstall(
            id: 'custom:${p.basename(entity.path)}',
            provider: ProtonProvider.local,
            version: p.basename(entity.path),
            displayName: p.basename(entity.path),
            path: entity.path,
          ),
        );
      }
    }
    installs.sort((a, b) => a.displayName.compareTo(b.displayName));
    return installs;
  }

  bool isValidProtonPath(String value) {
    if (value.isEmpty) return false;
    final executable = File(p.join(value, 'proton'));
    return executable.existsSync();
  }

  Future<UmuStatus> detectUmu() async {
    if (!supported) return const UmuStatus(available: false);
    try {
      final result = await _process.run('which', ['umu-run']);
      final path = result.stdout.toString().trim();
      return UmuStatus(
        available: result.exitCode == 0,
        path: path.isEmpty ? 'umu-run' : path,
      );
    } catch (_) {
      return const UmuStatus(available: false);
    }
  }

  Future<ProtonInstall> installRelease(
    ProtonRelease release, {
    required void Function(ProtonTask task) onProgress,
  }) async {
    if (!supported) {
      throw const ProtonFailure(
        LauncherErrorKind.protonUnavailable,
        'Proton is only supported on Linux',
      );
    }
    _stopped = false;
    final root = Directory(await protonInstallRootPath());
    final staging = Directory(
      p.join(root.path, '.staging-${release.id.safeName}'),
    );
    final archive = File(p.join(staging.path, release.archiveName));
    final extracted = Directory(p.join(staging.path, 'extract'));
    final target = Directory(p.join(root.path, release.displayName.safeName));
    try {
      await staging.create(recursive: true);
      await _downloadArchive(release, archive, onProgress);
      final expected = await _downloadChecksum(release);
      final actual = await _sha512File(archive);
      if (expected.isNotEmpty &&
          expected.toLowerCase() != actual.toLowerCase()) {
        throw ProtonFailure(
          LauncherErrorKind.protonChecksumFailed,
          'Proton checksum mismatch',
          'expected $expected, got $actual',
        );
      }
      _checkStopped();
      onProgress(
        ProtonTask(
          state: ProtonTaskState.installing,
          releaseId: release.id,
          displayName: release.displayName,
          progress: 0,
          message: '正在解压 Proton',
        ),
      );
      if (extracted.existsSync()) await extracted.delete(recursive: true);
      await extracted.create(recursive: true);
      await _extractArchive(archive, extracted);
      final installSource = await _findExtractedProtonDirectory(extracted);
      if (installSource == null) {
        throw const ProtonFailure(
          LauncherErrorKind.protonExtractFailed,
          'Extracted archive does not contain a Proton script',
        );
      }
      if (target.existsSync()) await target.delete(recursive: true);
      await installSource.rename(target.path);
      final install = ProtonInstall(
        id: release.id,
        provider: release.provider,
        version: release.version,
        displayName: release.displayName,
        path: target.path,
      );
      await File(
        p.join(target.path, _markerFileName),
      ).writeAsString(jsonEncode(install.toJson()), flush: true);
      onProgress(
        ProtonTask(
          state: ProtonTaskState.done,
          releaseId: release.id,
          displayName: release.displayName,
          progress: 100,
          message: 'Proton 已安装',
        ),
      );
      return install;
    } on ProtonAborted {
      rethrow;
    } on ProtonFailure {
      rethrow;
    } on FileSystemException catch (error) {
      throw ProtonFailure(
        LauncherErrorKind.protonExtractFailed,
        'Failed to install Proton files',
        error,
      );
    } finally {
      _cancelToken = null;
      _extractProcess = null;
      if (staging.existsSync()) {
        try {
          await staging.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  Future<void> removeInstall(ProtonInstall install) async {
    if (install.local) return;
    final root = p.normalize(await protonInstallRootPath());
    final target = Directory(install.path);
    final normalized = p.normalize(target.absolute.path);
    if ((!p.equals(root, normalized) && !p.isWithin(root, normalized)) ||
        !target.existsSync()) {
      return;
    }
    await target.delete(recursive: true);
  }

  void cancelInstall() {
    _stopped = true;
    _cancelToken?.cancel('proton install stopped');
    _extractProcess?.kill();
  }

  Future<void> _downloadArchive(
    ProtonRelease release,
    File archive,
    void Function(ProtonTask task) onProgress,
  ) async {
    _cancelToken = CancelToken();
    final watch = Stopwatch()..start();
    try {
      await _client.download(
        release.archiveUrl,
        archive.path,
        cancelToken: _cancelToken,
        options: Options(headers: {'User-Agent': 'BALauncher'}),
        onReceiveProgress: (received, total) {
          if (_stopped) throw const ProtonAborted();
          final elapsedSeconds = math.max(
            watch.elapsedMilliseconds / 1000,
            0.001,
          );
          final speed = received / elapsedSeconds;
          onProgress(
            ProtonTask(
              state: ProtonTaskState.downloading,
              releaseId: release.id,
              displayName: release.displayName,
              progress: total <= 0 ? 0 : (received / total * 100).floor(),
              downloadedSize: bytesToSize(received),
              totalSize: total <= 0
                  ? bytesToSize(release.sizeBytes)
                  : bytesToSize(total),
              speed: '${bytesToSize(speed)}/S',
              message: '正在下载 Proton',
            ),
          );
        },
      );
    } on DioException catch (error) {
      if (CancelToken.isCancel(error) || _stopped) throw const ProtonAborted();
      throw ProtonFailure(
        LauncherErrorKind.protonDownloadFailed,
        'Failed to download Proton',
        error,
      );
    }
    _checkStopped();
  }

  Future<String> _downloadChecksum(ProtonRelease release) async {
    try {
      final response = await _client.get<String>(
        release.checksumUrl,
        options: Options(
          responseType: ResponseType.plain,
          headers: {'User-Agent': 'BALauncher'},
        ),
      );
      return _extractChecksum(response.data ?? '', release.archiveName);
    } on DioException catch (error) {
      throw ProtonFailure(
        LauncherErrorKind.protonDownloadFailed,
        'Failed to download Proton checksum',
        error,
      );
    }
  }

  String _extractChecksum(String value, String archiveName) {
    final regex = RegExp(r'\b[a-fA-F0-9]{128}\b');
    final lines = const LineSplitter().convert(value);
    for (final line in lines) {
      if (line.contains(archiveName)) {
        final match = regex.firstMatch(line);
        if (match != null) return match.group(0)!;
      }
    }
    return regex.firstMatch(value)?.group(0) ?? '';
  }

  Future<String> _sha512File(File file) async {
    final digest = await sha512.bind(file.openRead()).first;
    _checkStopped();
    return digest.toString();
  }

  Future<void> _extractArchive(File archive, Directory target) async {
    try {
      _extractProcess = await _process.start('tar', [
        '-xf',
        archive.path,
        '-C',
        target.path,
      ]);
      unawaited(_extractProcess!.stdout.drain<void>());
      unawaited(_extractProcess!.stderr.drain<void>());
      final result = await _extractProcess!.exitCode;
      if (_stopped) throw const ProtonAborted();
      if (result != 0) {
        throw ProtonFailure(
          LauncherErrorKind.protonExtractFailed,
          'tar exited with code $result',
        );
      }
    } on ProcessException catch (error) {
      throw ProtonFailure(
        LauncherErrorKind.protonExtractFailed,
        'Failed to run tar',
        error,
      );
    }
  }

  Future<Directory?> _findExtractedProtonDirectory(Directory extracted) async {
    if (isValidProtonPath(extracted.path)) return extracted;
    await for (final entity in extracted.list(followLinks: false)) {
      if (entity is Directory && isValidProtonPath(entity.path)) return entity;
    }
    return null;
  }

  Future<Directory> _supportDirectory() async {
    if (_rootDirectory != null) return _rootDirectory;
    return getApplicationSupportDirectory();
  }

  void _checkStopped() {
    if (_stopped) throw const ProtonAborted();
  }
}

extension on String {
  String get safeName {
    return replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
  }
}
