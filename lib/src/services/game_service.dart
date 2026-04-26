import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../constants.dart';
import '../models/launcher_models.dart';
import '../utils/formatters.dart';
import '../utils/path_utils.dart';
import 'launcher_api.dart';
import 'manifest_service.dart';

enum GameStartResult { started, damaged, missing, failed }

class GameService {
  GameService({
    required LauncherApi api,
    required ManifestService manifestService,
  }) : _api = api,
       _manifestService = manifestService;

  final LauncherApi _api;
  final ManifestService _manifestService;

  String defaultDownloadPath() {
    final exeDir = p.dirname(Platform.resolvedExecutable);
    return ensureGameInstallPath(p.normalize(p.join(exeDir, '..')));
  }

  Future<String?> chooseInstallPath(
    String currentPath, {
    bool fillSuffix = true,
  }) async {
    nearestExistingDirectory(currentPath);
    final selected = await FilePicker.platform.getDirectoryPath();
    if (selected == null || selected.isEmpty) return null;
    return fillSuffix ? ensureGameInstallPath(selected) : selected;
  }

  Future<String> diskFreeSpace(String path) async {
    final existing = nearestExistingDirectory(path);
    if (existing == null) return '--';
    if (!Platform.isWindows) return '--';
    final root = p
        .rootPrefix(existing)
        .replaceAll(r'\', '')
        .replaceAll(':', '');
    try {
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        "(Get-PSDrive -Name '$root').Free",
      ]);
      final value = int.tryParse(result.stdout.toString().trim());
      return value == null ? '--' : bytesToSize(value);
    } catch (_) {
      return '--';
    }
  }

  GameConfig checkGame(String gamePath) {
    if (gamePath.isEmpty || p.basename(gamePath) != gameDirectoryName) {
      return GameConfig.empty();
    }
    return _manifestService.readGameConfigFile(
      p.join(gamePath, gameConfigFileName),
    );
  }

  Future<GameStartResult> startGame(GameConfig config, String gamePath) async {
    if (!config.isValid || gamePath.isEmpty) return GameStartResult.missing;
    try {
      final damaged = await localGameStartCheck(gamePath);
      if (damaged.isNotEmpty) return GameStartResult.damaged;
    } catch (_) {
      return GameStartResult.failed;
    }

    final exe = File(p.join(gamePath, '${config.name}.exe'));
    if (!exe.existsSync()) return GameStartResult.missing;
    try {
      await Process.start(
        exe.path,
        config.params,
        workingDirectory: gamePath,
        mode: ProcessStartMode.detached,
      );
      await loadClickCodeFile(gamePath);
      return GameStartResult.started;
    } catch (_) {
      return GameStartResult.failed;
    }
  }

  Future<List<ManifestFile>> localGameStartCheck(String gamePath) async {
    final files = await _getCurrentManifestFiles(gamePath);
    return _manifestService.checkStat(files, gamePath).needDownload;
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

  Future<bool> loadClickCodeFile(String gamePath) async {
    try {
      final userData = await getApplicationSupportDirectory();
      final source = File(p.join(userData.path, clickCodeFileName));
      if (!source.existsSync() || gamePath.isEmpty) return false;
      final target = File(p.join(gamePath, clickCodeFileName));
      await target.writeAsBytes(await source.readAsBytes(), flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> recoverGamesFolder() async {
    try {
      final temp = await getTemporaryDirectory();
      final file = File(p.join(temp.path, 'temp-yo-star-games-ja.txt'));
      if (!file.existsSync()) return;
      final tempFolderPath = await file.readAsString();
      final tempDir = Directory(tempFolderPath);
      if (tempDir.existsSync()) {
        final currentInstallFolder = p.dirname(Platform.resolvedExecutable);
        final target = Directory(p.join(currentInstallFolder, yostarRootName));
        if (!target.existsSync()) {
          await tempDir.rename(target.path);
        }
      }
      await file.delete();
    } catch (_) {}
  }

  Future<bool> uninstall(
    String gamePath, {
    void Function(double progress)? onProgress,
  }) async {
    if (!_canUninstall(gamePath)) return false;
    final config = checkGame(gamePath);
    if (!config.isValid) return false;
    if (await isExeRunning('${config.name}.exe')) return false;
    final manifest = _manifestService.readManifestFile(
      p.join(gamePath, manifestFileName),
    );
    await _manifestService.removeFiles(
      gamePath,
      manifest.files,
      onProgress: onProgress,
    );
    for (final name in [manifestFileName, gameConfigFileName]) {
      final file = File(p.join(gamePath, name));
      if (file.existsSync()) await file.delete();
    }
    return true;
  }

  bool _canUninstall(String gamePath) {
    if (gamePath.isEmpty || p.basename(gamePath) != gameDirectoryName) {
      return false;
    }
    final dir = Directory(gamePath);
    if (!dir.existsSync()) return false;
    final normalized = p.normalize(dir.absolute.path).toLowerCase();
    final protected = <String>{
      Platform.environment['SystemRoot']?.toLowerCase() ?? '',
      Platform.environment['SystemDrive']?.toLowerCase() ?? '',
      Platform.environment['USERPROFILE']?.toLowerCase() ?? '',
      Platform.environment['LOCALAPPDATA']?.toLowerCase() ?? '',
      p.dirname(Platform.resolvedExecutable).toLowerCase(),
    }..remove('');
    if (RegExp(r'^[a-z]:\\?$').hasMatch(normalized)) {
      return false;
    }
    return !protected.contains(normalized);
  }

  Future<bool> isExeRunning(String exeName) async {
    if (!Platform.isWindows) return false;
    try {
      final result = await Process.run('tasklist', [
        '/FO',
        'CSV',
        '/NH',
        '/FI',
        'IMAGENAME eq $exeName',
      ]);
      return result.stdout.toString().contains(exeName);
    } catch (_) {
      return false;
    }
  }

  Future<void> openOfficialWebsite() async {
    await launchUrlString(
      officialWebsiteUrl,
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> openExternalUrl(String url) async {
    if (url.isEmpty) return;
    await launchUrlString(url, mode: LaunchMode.externalApplication);
  }
}
