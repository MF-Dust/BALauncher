enum ProxyMode { system, direct }

enum LauncherView { menu, download, progress, control }

enum DownloadState { idle, loading, downloading, paused }

enum ProgressStage {
  idle,
  updateTips,
  updateCheck,
  repairCheck,
  repairConfirm,
  checkGame,
  installGame,
  done,
  error,
}

class ProxyInfo {
  const ProxyInfo({this.url = '', this.noProxy = ''});

  final String url;
  final String noProxy;

  bool get enabled => url.isNotEmpty;
}

class ManifestFile {
  const ManifestFile({
    required this.path,
    required this.size,
    required this.hash,
    this.vc,
  });

  final String path;
  final String size;
  final String hash;
  final String? vc;

  int get sizeBytes => int.tryParse(size) ?? 0;

  factory ManifestFile.fromJson(Map<String, dynamic> json) {
    return ManifestFile(
      path: json['path']?.toString() ?? '',
      size: json['size']?.toString() ?? '0',
      hash: json['hash']?.toString() ?? '',
      vc: json['vc']?.toString(),
    );
  }

  Map<String, dynamic> toJson({bool includeVc = true}) {
    final json = <String, dynamic>{'path': path, 'size': size, 'hash': hash};
    if (includeVc && vc != null) json['vc'] = vc;
    return json;
  }

  ManifestFile copyWith({String? vc}) {
    return ManifestFile(path: path, size: size, hash: hash, vc: vc ?? this.vc);
  }
}

class GameManifest {
  const GameManifest({
    required this.name,
    required this.version,
    required this.basis,
    required this.files,
    this.vc,
    this.source = '',
  });

  final String name;
  final String version;
  final String basis;
  final List<ManifestFile> files;
  final String? vc;
  final String source;

  factory GameManifest.empty() {
    return const GameManifest(name: '', version: '', basis: '', files: []);
  }

  factory GameManifest.fromJson(Map<String, dynamic> json) {
    final files =
        (json['files'] ?? json['file'] ?? <dynamic>[]) as List<dynamic>;
    return GameManifest(
      name: json['name']?.toString() ?? '',
      version: json['version']?.toString() ?? '',
      basis: json['basis']?.toString() ?? '',
      source: json['source']?.toString() ?? '',
      vc: json['vc']?.toString(),
      files: files
          .whereType<Map>()
          .map((item) => ManifestFile.fromJson(Map<String, dynamic>.from(item)))
          .where((item) => item.path.isNotEmpty)
          .toList(),
    );
  }

  Map<String, dynamic> toJson({bool includeVc = true}) {
    final json = <String, dynamic>{
      'name': name,
      'version': version,
      'basis': basis,
      'files': files.map((file) => file.toJson(includeVc: includeVc)).toList(),
    };
    if (includeVc && vc != null) json['vc'] = vc;
    return json;
  }
}

class GameConfig {
  const GameConfig({
    this.tag = '',
    this.version = '',
    this.name = '',
    this.params = const [],
    this.vc,
  });

  final String tag;
  final String version;
  final String name;
  final List<String> params;
  final String? vc;

  bool get isValid => version.isNotEmpty && name.isNotEmpty;

  factory GameConfig.empty() => const GameConfig();

  factory GameConfig.fromJson(Map<String, dynamic> json) {
    return GameConfig(
      tag: json['tag']?.toString() ?? '',
      version: json['version']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      params: (json['params'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(),
      vc: json['vc']?.toString(),
    );
  }

  Map<String, dynamic> toJson({bool includeVc = true}) {
    final json = <String, dynamic>{
      'tag': tag,
      'version': version,
      'name': name,
      'params': params,
    };
    if (includeVc && vc != null) json['vc'] = vc;
    return json;
  }

  GameConfig copyWith({String? vc}) {
    return GameConfig(
      tag: tag,
      version: version,
      name: name,
      params: params,
      vc: vc ?? this.vc,
    );
  }
}

class GameInfo {
  const GameInfo({
    required this.latestVersion,
    required this.latestFilePath,
    required this.lowestVersion,
    required this.startExeName,
    required this.startParams,
    required this.decompressionSize,
  });

  final String latestVersion;
  final String latestFilePath;
  final String lowestVersion;
  final String startExeName;
  final List<String> startParams;
  final String decompressionSize;

  bool get isValid => latestVersion.isNotEmpty && latestFilePath.isNotEmpty;

  factory GameInfo.fromJson(Map<String, dynamic> json) {
    return GameInfo(
      latestVersion: json['game_latest_version']?.toString() ?? '',
      latestFilePath: json['game_latest_file_path']?.toString() ?? '',
      lowestVersion: json['game_lowest_version']?.toString() ?? '',
      startExeName: json['game_start_exe_name']?.toString() ?? '',
      startParams: (json['game_start_params'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(),
      decompressionSize: (json['decompression_size']?.toString() ?? '--')
          .replaceAll(' ', ''),
    );
  }
}

class ClientInfo {
  const ClientInfo({
    this.backgroundImageUrl = '',
    this.backgroundImageCrc = '',
    this.noticeOpen = false,
    this.noticeContent = '',
    this.exitLauncherOpen = false,
    this.configOpen = false,
    this.copyright = '',
    this.privacyPolicy = '',
    this.userAgreement = '',
  });

  final String backgroundImageUrl;
  final String backgroundImageCrc;
  final bool noticeOpen;
  final String noticeContent;
  final bool exitLauncherOpen;
  final bool configOpen;
  final String copyright;
  final String privacyPolicy;
  final String userAgreement;

  factory ClientInfo.fromJson(Map<String, dynamic> json) {
    return ClientInfo(
      backgroundImageUrl: json['launcher_background_img']?.toString() ?? '',
      backgroundImageCrc:
          json['launcher_background_img_crc64']?.toString() ?? '',
      noticeOpen: json['notice_pop_open'] == true,
      noticeContent: json['notice_content']?.toString() ?? '',
      exitLauncherOpen: json['exit_launcher_open'] == true,
      configOpen: json['config_open'] == true,
      copyright: json['copyright_information']?.toString() ?? '',
      privacyPolicy: json['privacy_policy']?.toString() ?? '',
      userAgreement: json['user_agreement']?.toString() ?? '',
    );
  }
}

class CdnInfo {
  const CdnInfo({required this.primary, required this.backup});

  final String primary;
  final String backup;

  factory CdnInfo.fromJson(Map<String, dynamic> json) {
    return CdnInfo(
      primary: json['primary_cdn']?.toString() ?? '',
      backup: json['back_up_cdn']?.toString() ?? '',
    );
  }
}

class DownloadProgress {
  const DownloadProgress({
    this.progress = 0,
    this.downloadedSize = '0KB',
    this.totalSize = '0KB',
    this.speed = '0KB/S',
    this.remaining = '--',
  });

  final int progress;
  final String downloadedSize;
  final String totalSize;
  final String speed;
  final String remaining;
}

class InstallProgress {
  const InstallProgress({
    this.stage = ProgressStage.idle,
    this.progress = 0,
    this.speed = '',
    this.remaining = '',
  });

  final ProgressStage stage;
  final double progress;
  final String speed;
  final String remaining;
}

class DownloadTask {
  const DownloadTask({
    this.state = DownloadState.idle,
    this.repair = false,
    this.version = '',
    this.basis = '',
    this.path = '',
    this.gameExeName = '',
    this.gameParams = const [],
    this.lastProgress = 0,
  });

  final DownloadState state;
  final bool repair;
  final String version;
  final String basis;
  final String path;
  final String gameExeName;
  final List<String> gameParams;
  final int lastProgress;

  bool get active =>
      state == DownloadState.loading || state == DownloadState.downloading;

  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    return DownloadTask(
      state: DownloadState.values.firstWhere(
        (state) => state.name == json['state'],
        orElse: () => DownloadState.idle,
      ),
      repair: json['repair'] == true,
      version: json['version']?.toString() ?? '',
      basis: json['basis']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      gameExeName: json['gameExeName']?.toString() ?? '',
      gameParams: (json['gameParams'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(),
      lastProgress: (json['lastProgress'] as num?)?.round() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'state': state.name,
      'repair': repair,
      'version': version,
      'basis': basis,
      'path': path,
      'gameExeName': gameExeName,
      'gameParams': gameParams,
      'lastProgress': lastProgress,
    };
  }

  DownloadTask copyWith({
    DownloadState? state,
    bool? repair,
    String? version,
    String? basis,
    String? path,
    String? gameExeName,
    List<String>? gameParams,
    int? lastProgress,
  }) {
    return DownloadTask(
      state: state ?? this.state,
      repair: repair ?? this.repair,
      version: version ?? this.version,
      basis: basis ?? this.basis,
      path: path ?? this.path,
      gameExeName: gameExeName ?? this.gameExeName,
      gameParams: gameParams ?? this.gameParams,
      lastProgress: lastProgress ?? this.lastProgress,
    );
  }
}
