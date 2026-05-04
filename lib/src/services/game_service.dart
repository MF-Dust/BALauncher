import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../constants.dart';
import '../models/launcher_models.dart';
import '../utils/formatters.dart';
import '../utils/path_utils.dart';
import 'host_platform.dart';
import 'launcher_api.dart';
import 'manifest_service.dart';
import 'process_service.dart';

enum GameStartResult { started, damaged, missing, failed }

class GameService {
  GameService({
    required LauncherApi api,
    required ManifestService manifestService,
    HostPlatform platform = const HostPlatform(),
    ProcessService process = const ProcessService(),
  }) : _api = api,
       _manifestService = manifestService,
       _platform = platform,
       _process = process;

  final LauncherApi _api;
  final ManifestService _manifestService;
  final HostPlatform _platform;
  final ProcessService _process;

  String defaultDownloadPath() {
    if (_platform.isLinux) {
      final home = _platform.homeDirectory;
      if (home.isNotEmpty) {
        return p.posix.join(home, 'Games', yostarRootName, gameDirectoryName);
      }
    }
    final exeDir = p.dirname(_platform.resolvedExecutable);
    return ensureGameInstallPath(p.normalize(p.join(exeDir, '..')));
  }

  Future<String?> chooseInstallPath(
    String currentPath, {
    bool fillSuffix = true,
  }) async {
    final selected = await FilePicker.getDirectoryPath(
      initialDirectory: nearestExistingDirectory(currentPath),
    );
    if (selected == null || selected.isEmpty) return null;
    return fillSuffix ? ensureGameInstallPath(selected) : selected;
  }

  String? resolveGameDirectory(String value) {
    if (value.isEmpty) return null;
    final normalized = p.normalize(value);
    final candidates = <String>[
      if (_sameName(p.basename(normalized), gameDirectoryName)) normalized,
      if (_sameName(p.basename(normalized), yostarRootName))
        p.join(normalized, gameDirectoryName),
      p.join(normalized, yostarRootName, gameDirectoryName),
    ];
    final seen = <String>{};
    for (final candidate in candidates) {
      final key = p.normalize(candidate).toLowerCase();
      if (!seen.add(key)) continue;
      if (Directory(candidate).existsSync() &&
          _sameName(p.basename(candidate), gameDirectoryName)) {
        return candidate;
      }
    }
    if (_sameName(p.basename(normalized), gameDirectoryName)) {
      return normalized;
    }
    return null;
  }

  Future<String> diskFreeSpace(String path) async {
    final existing = nearestExistingDirectory(path);
    if (existing == null) return '--';
    if (_platform.isLinux) return _linuxDiskFreeSpace(existing);
    if (!_platform.isWindows) return '--';
    final root = p
        .rootPrefix(existing)
        .replaceAll('\\', '')
        .replaceAll(':', '');
    try {
      final result = await _process.run('powershell', [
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

  Future<String> _linuxDiskFreeSpace(String path) async {
    try {
      final result = await _process.run('df', ['-Pk', path]);
      if (result.exitCode != 0) return '--';
      final lines = result.stdout.toString().trim().split(RegExp(r'\r?\n'));
      if (lines.length < 2) return '--';
      final columns = lines.last.trim().split(RegExp(r'\s+'));
      if (columns.length < 4) return '--';
      final availableKb = int.tryParse(columns[3]);
      return availableKb == null ? '--' : bytesToSize(availableKb * 1024);
    } catch (_) {
      return '--';
    }
  }

  GameConfig checkGame(String gamePath) {
    final resolved = resolveGameDirectory(gamePath);
    if (resolved == null || !Directory(resolved).existsSync()) {
      return GameConfig.empty();
    }
    final config = _manifestService.readGameConfigFile(
      p.join(resolved, gameConfigFileName),
    );
    return config.isValid ? config : _detectInstalledGame(resolved);
  }

  GameConfig _detectInstalledGame(String gamePath) {
    final manifest = _manifestService.readManifestFile(
      p.join(gamePath, manifestFileName),
    );
    if (manifest.name != gameTag || manifest.version.isEmpty) {
      return GameConfig.empty();
    }
    final mainExe = _detectMainExecutable(gamePath, manifest);
    if (mainExe == null) return GameConfig.empty();
    final loader = _detectLoaderExecutable(gamePath);
    if (loader != null) {
      return GameConfig(
        tag: gameTag,
        version: manifest.version,
        name: p.basenameWithoutExtension(loader),
        params: [mainExe],
      );
    }
    return GameConfig(
      tag: gameTag,
      version: manifest.version,
      name: p.basenameWithoutExtension(mainExe),
    );
  }

  String? _detectMainExecutable(String gamePath, GameManifest manifest) {
    const preferred = 'BlueArchive.exe';
    if (File(p.join(gamePath, preferred)).existsSync()) return preferred;
    for (final file in manifest.files) {
      final name = p.basename(file.path.replaceAll('\\', '/'));
      final lower = name.toLowerCase();
      if (lower.endsWith('.exe') &&
          !lower.startsWith('xldr_') &&
          !lower.contains('crashhandler')) {
        if (File(p.join(gamePath, name)).existsSync()) return name;
      }
    }
    return _listExecutables(gamePath).firstWhere((name) {
      final lower = name.toLowerCase();
      return !lower.startsWith('xldr_') && !lower.contains('crashhandler');
    }, orElse: () => '').emptyToNull;
  }

  String? _detectLoaderExecutable(String gamePath) {
    final loaderPattern = RegExp(
      r'^xldr_.*_loader_x64\.exe$',
      caseSensitive: false,
    );
    return _listExecutables(
      gamePath,
    ).firstWhere(loaderPattern.hasMatch, orElse: () => '').emptyToNull;
  }

  List<String> _listExecutables(String gamePath) {
    try {
      return Directory(gamePath)
          .listSync()
          .whereType<File>()
          .map((file) => p.basename(file.path))
          .where((name) => name.toLowerCase().endsWith('.exe'))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<GameStartResult> startGame(
    GameConfig config,
    String gamePath, {
    ProtonLaunchConfig? proton,
  }) async {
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
      if (_platform.isLinux) {
        if (proton == null) return GameStartResult.failed;
        await _startWithProton(
          exe,
          _resolveStartParams(gamePath, config.params),
          gamePath,
          proton,
        );
        await loadClickCodeFile(gamePath);
        return GameStartResult.started;
      }
      await _startExecutable(
        exe,
        _resolveStartParams(gamePath, config.params),
        gamePath,
      );
      await loadClickCodeFile(gamePath);
      return GameStartResult.started;
    } catch (_) {
      return GameStartResult.failed;
    }
  }

  Future<void> _startWithProton(
    File exe,
    List<String> params,
    String workingDirectory,
    ProtonLaunchConfig proton,
  ) async {
    await Directory(proton.prefixPath).create(recursive: true);
    final environment = <String, String>{
      if (proton.useUmu) ...{
        'WINEPREFIX': proton.prefixPath,
        'GAMEID': proton.gameId,
        'STORE': proton.store,
        'PROTONPATH': proton.protonPath,
      } else ...{
        'WINEPREFIX': proton.prefixPath,
        'STEAM_COMPAT_DATA_PATH': proton.prefixPath,
        'STEAM_COMPAT_CLIENT_INSTALL_PATH': proton.prefixPath,
      },
    };
    if (proton.useUmu) {
      await _process.startDetached(
        proton.umuPath,
        [exe.path, ...params],
        workingDirectory: workingDirectory,
        environment: environment,
      );
      return;
    }
    final protonExecutable = File(p.join(proton.protonPath, 'proton'));
    if (!protonExecutable.existsSync()) {
      throw ProcessException(proton.protonExecutable, const [], 'not found');
    }
    await _process.startDetached(
      protonExecutable.path,
      ['waitforexitandrun', exe.path, ...params],
      workingDirectory: workingDirectory,
      environment: environment,
    );
  }

  Future<void> _startExecutable(
    File exe,
    List<String> params,
    String workingDirectory,
  ) async {
    if (_requiresElevatedLaunch(exe)) {
      await _startElevated(exe, params, workingDirectory);
      return;
    }
    try {
      await _process.startDetached(
        exe.path,
        params,
        workingDirectory: workingDirectory,
      );
    } on ProcessException catch (error) {
      if (_isElevationFailure(error)) {
        await _startElevated(exe, params, workingDirectory);
        return;
      }
      rethrow;
    }
  }

  List<String> _resolveStartParams(String gamePath, List<String> params) {
    return params.map((param) {
      if (param.isEmpty || p.isAbsolute(param)) return param;
      final candidate = p.join(gamePath, param);
      return File(candidate).existsSync() ? candidate : param;
    }).toList();
  }

  bool _requiresElevatedLaunch(File exe) {
    if (!_platform.isWindows) return false;
    return p.basename(exe.path).toLowerCase().startsWith('xldr_');
  }

  bool _isElevationFailure(ProcessException error) {
    if (!_platform.isWindows) return false;
    final message = error.toString().toLowerCase();
    return message.contains('requires elevation') ||
        message.contains('error code 740') ||
        message.contains('请求的操作需要提升') ||
        message.contains('740');
  }

  Future<void> _startElevated(
    File exe,
    List<String> params,
    String workingDirectory,
  ) async {
    final args = params.map(_windowsArgument).join(' ');
    final argumentList = args.isEmpty ? '' : ' -ArgumentList ${_psQuote(args)}';
    final script =
        "\$ErrorActionPreference = 'Stop'; "
        'Start-Process -FilePath ${_psQuote(exe.path)}'
        '$argumentList'
        ' -WorkingDirectory ${_psQuote(workingDirectory)}'
        ' -Verb RunAs';
    final result = await _process.run('powershell', [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-EncodedCommand',
      _powershellEncodedCommand(script),
    ]);
    if (result.exitCode != 0) {
      throw ProcessException(
        'powershell',
        const [],
        '${result.stdout}${result.stderr}',
        result.exitCode,
      );
    }
  }

  Uint8List _powershellEncodedCommandBytes(String script) {
    // PowerShell -EncodedCommand expects base64 of UTF-16-LE bytes.
    // String.codeUnits yields the UTF-16 code units (including surrogate
    // pairs for chars above U+FFFF), each in [0, 0xFFFF]; we just emit
    // little-endian bytes for each unit.
    final bytes = Uint8List(script.codeUnits.length * 2);
    for (var i = 0; i < script.codeUnits.length; i++) {
      final unit = script.codeUnits[i];
      bytes[i * 2] = unit & 0xff;
      bytes[i * 2 + 1] = (unit >> 8) & 0xff;
    }
    return bytes;
  }

  String _powershellEncodedCommand(String script) {
    return base64Encode(_powershellEncodedCommandBytes(script));
  }

  String _psQuote(String value) => "'${value.replaceAll("'", "''")}'";

  String _windowsArgument(String value) {
    final escaped = value.replaceAll('"', r'\"');
    return '"$escaped"';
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
        final currentInstallFolder = p.dirname(_platform.resolvedExecutable);
        final target = Directory(p.join(currentInstallFolder, yostarRootName));
        if (!target.existsSync()) {
          await tempDir.rename(target.path);
        }
      }
      await file.delete();
    } catch (_) {}
  }

  Future<UninstallResult> uninstall(
    String gamePath, {
    void Function(double progress)? onProgress,
  }) async {
    if (!_canUninstall(gamePath)) return UninstallResult.invalidPath;
    final config = checkGame(gamePath);
    if (!config.isValid) return UninstallResult.invalidGame;
    if (await isExeRunning('${config.name}.exe')) {
      return UninstallResult.gameRunning;
    }
    try {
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
      return UninstallResult.success;
    } catch (_) {
      return UninstallResult.failed;
    }
  }

  bool _canUninstall(String gamePath) {
    if (gamePath.isEmpty || p.basename(gamePath) != gameDirectoryName) {
      return false;
    }
    final dir = Directory(gamePath);
    if (!dir.existsSync()) return false;
    final normalized = p.normalize(dir.absolute.path).toLowerCase();
    final protected = <String>{
      _platform.environment['SystemRoot']?.toLowerCase() ?? '',
      _platform.environment['SystemDrive']?.toLowerCase() ?? '',
      _platform.environment['USERPROFILE']?.toLowerCase() ?? '',
      _platform.environment['LOCALAPPDATA']?.toLowerCase() ?? '',
      p.dirname(_platform.resolvedExecutable).toLowerCase(),
    }..remove('');
    if (RegExp(r'^[a-z]:\\?$').hasMatch(normalized)) {
      return false;
    }
    return !protected.contains(normalized);
  }

  Future<bool> isExeRunning(String exeName) async {
    if (!_platform.isWindows) return false;
    try {
      final result = await _process.run('tasklist', [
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

  bool _sameName(String left, String right) =>
      left.toLowerCase() == right.toLowerCase();
}

extension on String {
  String? get emptyToNull => isEmpty ? null : this;
}
