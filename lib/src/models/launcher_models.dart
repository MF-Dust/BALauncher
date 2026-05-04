enum ProxyMode { system, direct }

enum CdnSource { original, localized }

enum LauncherView { menu, download, progress, control }

enum DownloadState { idle, loading, downloading, paused }

enum ProtonProvider { dwproton, protonGe, local }

enum ProtonTaskState { idle, refreshing, downloading, installing, done, failed }

enum LauncherDialogStyle { message, mini, notice }

enum LauncherDialogAction {
  none,
  cancel,
  exitLauncher,
  retryDownload,
  updateGame,
  quickRepair,
}

enum LauncherErrorKind {
  none,
  noSpace,
  network,
  manifest,
  system,
  downloadFailed,
  noGame,
  damaged,
  updateRequired,
  uninstallFailed,
  uninstallRunning,
  launcherUpdateUnavailable,
  protonUnavailable,
  protonDownloadFailed,
  protonChecksumFailed,
  protonExtractFailed,
  umuUnavailable,
}

enum LauncherUpdateState {
  idle,
  checking,
  available,
  downloading,
  downloaded,
  unavailable,
  error,
}

enum UninstallResult { success, invalidPath, invalidGame, gameRunning, failed }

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

class LauncherDialogRequest {
  const LauncherDialogRequest({
    required this.id,
    required this.title,
    required this.content,
    this.style = LauncherDialogStyle.message,
    this.confirmText = '确认',
    this.cancelText,
    this.confirmAction = LauncherDialogAction.none,
    this.cancelAction = LauncherDialogAction.cancel,
    this.closeAction = LauncherDialogAction.cancel,
    this.closeable = true,
    this.highlightContent = '',
  });

  final int id;
  final String title;
  final String content;
  final LauncherDialogStyle style;
  final String confirmText;
  final String? cancelText;
  final LauncherDialogAction confirmAction;
  final LauncherDialogAction cancelAction;
  final LauncherDialogAction closeAction;
  final bool closeable;
  final String highlightContent;
}

class BannerItem {
  const BannerItem({
    this.title = '',
    required this.imageUrl,
    this.linkUrl = '',
  });

  final String title;
  final String imageUrl;
  final String linkUrl;
}

class NewsItem {
  const NewsItem({required this.title, this.date = '', this.linkUrl = ''});

  final String title;
  final String date;
  final String linkUrl;
}

class NewsCategory {
  const NewsCategory({required this.label, required this.items});

  final String label;
  final List<NewsItem> items;
}

class SocialLink {
  const SocialLink({required this.channel, required this.url, this.qrUrl = ''});

  final String channel;
  final String url;
  final String qrUrl;
}

class SupportContact {
  const SupportContact({
    this.enabled = false,
    this.webUrl = '',
    this.mailUrl = '',
  });

  final bool enabled;
  final String webUrl;
  final String mailUrl;

  String get launchUrl {
    if (webUrl.isNotEmpty) return webUrl;
    if (mailUrl.isNotEmpty) return 'mailto:$mailUrl';
    return '';
  }
}

class MediaInfo {
  const MediaInfo({
    this.links = const [],
    this.support = const SupportContact(),
  });

  final List<SocialLink> links;
  final SupportContact support;
}

class LauncherContent {
  const LauncherContent({
    this.banners = const [],
    this.newsCategories = const [],
    this.bannerLoop = false,
    this.bannerInterval = const Duration(seconds: 5),
  });

  final List<BannerItem> banners;
  final List<NewsCategory> newsCategories;
  final bool bannerLoop;
  final Duration bannerInterval;
}

class LauncherNotice {
  const LauncherNotice({
    this.open = false,
    this.content = '',
    this.exitLauncherOpen = false,
  });

  final bool open;
  final String content;
  final bool exitLauncherOpen;

  bool get shouldShow => open && content.isNotEmpty;
}

class LauncherUpdateInfo {
  const LauncherUpdateInfo({
    this.state = LauncherUpdateState.idle,
    this.version = '',
    this.progress = 0,
    this.downloadedSize = '',
    this.totalSize = '',
  });

  final LauncherUpdateState state;
  final String version;
  final int progress;
  final String downloadedSize;
  final String totalSize;

  LauncherUpdateInfo copyWith({
    LauncherUpdateState? state,
    String? version,
    int? progress,
    String? downloadedSize,
    String? totalSize,
  }) {
    return LauncherUpdateInfo(
      state: state ?? this.state,
      version: version ?? this.version,
      progress: progress ?? this.progress,
      downloadedSize: downloadedSize ?? this.downloadedSize,
      totalSize: totalSize ?? this.totalSize,
    );
  }
}

class ProtonRelease {
  const ProtonRelease({
    required this.provider,
    required this.version,
    required this.displayName,
    required this.archiveName,
    required this.archiveUrl,
    required this.checksumUrl,
    required this.htmlUrl,
    required this.sizeBytes,
  });

  final ProtonProvider provider;
  final String version;
  final String displayName;
  final String archiveName;
  final String archiveUrl;
  final String checksumUrl;
  final String htmlUrl;
  final int sizeBytes;

  String get id => '${provider.name}:$version';
}

class ProtonInstall {
  const ProtonInstall({
    required this.id,
    required this.provider,
    required this.version,
    required this.displayName,
    required this.path,
    this.local = false,
  });

  final String id;
  final ProtonProvider provider;
  final String version;
  final String displayName;
  final String path;
  final bool local;

  factory ProtonInstall.fromJson(Map<String, dynamic> json, String path) {
    final provider = ProtonProvider.values.firstWhere(
      (item) => item.name == json['provider'],
      orElse: () => ProtonProvider.local,
    );
    final version = json['version']?.toString() ?? '';
    final displayName = json['displayName']?.toString() ?? version;
    return ProtonInstall(
      id: json['id']?.toString() ?? '${provider.name}:$version',
      provider: provider,
      version: version,
      displayName: displayName,
      path: path,
      local: json['local'] == true,
    );
  }

  factory ProtonInstall.local(String path) {
    return ProtonInstall(
      id: 'local:$path',
      provider: ProtonProvider.local,
      version: 'local',
      displayName: '本地 Proton',
      path: path,
      local: true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'provider': provider.name,
      'version': version,
      'displayName': displayName,
      'local': local,
    };
  }

  String get protonExecutable => '$path/proton';
}

class ProtonTask {
  const ProtonTask({
    this.state = ProtonTaskState.idle,
    this.releaseId = '',
    this.displayName = '',
    this.progress = 0,
    this.downloadedSize = '',
    this.totalSize = '',
    this.speed = '',
    this.message = '',
  });

  final ProtonTaskState state;
  final String releaseId;
  final String displayName;
  final int progress;
  final String downloadedSize;
  final String totalSize;
  final String speed;
  final String message;

  bool get active =>
      state == ProtonTaskState.downloading ||
      state == ProtonTaskState.installing;

  ProtonTask copyWith({
    ProtonTaskState? state,
    String? releaseId,
    String? displayName,
    int? progress,
    String? downloadedSize,
    String? totalSize,
    String? speed,
    String? message,
  }) {
    return ProtonTask(
      state: state ?? this.state,
      releaseId: releaseId ?? this.releaseId,
      displayName: displayName ?? this.displayName,
      progress: progress ?? this.progress,
      downloadedSize: downloadedSize ?? this.downloadedSize,
      totalSize: totalSize ?? this.totalSize,
      speed: speed ?? this.speed,
      message: message ?? this.message,
    );
  }
}

class ProtonLaunchConfig {
  const ProtonLaunchConfig({
    required this.protonPath,
    required this.prefixPath,
    required this.useUmu,
    this.umuPath = 'umu-run',
    this.gameId = 'umu-bluearchive-jp',
    this.store = 'none',
  });

  final String protonPath;
  final String prefixPath;
  final bool useUmu;
  final String umuPath;
  final String gameId;
  final String store;

  String get protonExecutable => '$protonPath/proton';
}

List<ProtonRelease> parseProtonReleases(ProtonProvider provider, dynamic data) {
  if (data is! List) return const [];
  return data
      .whereType<Map<dynamic, dynamic>>()
      .map((item) => _parseProtonRelease(provider, item))
      .whereType<ProtonRelease>()
      .toList();
}

ProtonRelease? _parseProtonRelease(
  ProtonProvider provider,
  Map<dynamic, dynamic> json,
) {
  final assets = json['assets'];
  if (assets is! List) return null;
  final archive = assets
      .whereType<Map<dynamic, dynamic>>()
      .where((asset) {
        final name = asset['name']?.toString().toLowerCase() ?? '';
        if (name.endsWith('.torrent')) return false;
        final supportedArchive =
            name.endsWith('.tar.xz') || name.endsWith('.tar.gz');
        if (!supportedArchive) return false;
        return provider != ProtonProvider.dwproton || name.contains('x86_64');
      })
      .fold<Map<dynamic, dynamic>?>(null, (best, asset) {
        if (best == null) return asset;
        final size = (asset['size'] as num?)?.toInt() ?? 0;
        final bestSize = (best['size'] as num?)?.toInt() ?? 0;
        return size > bestSize ? asset : best;
      });
  final checksum = assets.whereType<Map<dynamic, dynamic>>().firstWhere(
    (asset) =>
        (asset['name']?.toString().toLowerCase() ?? '').contains('sha512'),
    orElse: () => const {},
  );
  if (archive == null || checksum.isEmpty) return null;
  final tag = json['tag_name']?.toString() ?? json['name']?.toString() ?? '';
  final archiveUrl = archive['browser_download_url']?.toString() ?? '';
  final checksumUrl = checksum['browser_download_url']?.toString() ?? '';
  if (tag.isEmpty || archiveUrl.isEmpty || checksumUrl.isEmpty) return null;
  return ProtonRelease(
    provider: provider,
    version: tag,
    displayName: tag,
    archiveName: archive['name']?.toString() ?? '$tag.tar.gz',
    archiveUrl: archiveUrl,
    checksumUrl: checksumUrl,
    htmlUrl: json['html_url']?.toString() ?? archiveUrl,
    sizeBytes: (archive['size'] as num?)?.toInt() ?? 0,
  );
}

LauncherContent parseLauncherContent(Map<String, dynamic>? data) {
  if (data == null) return const LauncherContent();
  final intervalSeconds = (data['time_interval'] as num?)?.toInt() ?? 5;
  return LauncherContent(
    banners: parseBannerItems(data),
    newsCategories: parseNewsCategories(data),
    bannerLoop: data['banner_loop'] == true,
    bannerInterval: Duration(
      seconds: intervalSeconds <= 0 ? 5 : intervalSeconds,
    ),
  );
}

List<BannerItem> parseBannerItems(Map<String, dynamic>? data) {
  if (data == null || data['operations_resource_open'] == false) {
    return const [];
  }
  final list = data['operations_banner_list'];
  if (list is! List) return const [];
  return list
      .whereType<Map<dynamic, dynamic>>()
      .map(
        (item) => BannerItem(
          title: item['banner_title']?.toString() ?? '',
          imageUrl: item['banner_img']?.toString() ?? '',
          linkUrl: item['jump_url']?.toString() ?? '',
        ),
      )
      .where((item) => item.imageUrl.isNotEmpty)
      .toList();
}

List<NewsCategory> parseNewsCategories(Map<String, dynamic>? data) {
  if (data == null) return const [];
  final result = <NewsCategory>[];
  final newsList = data['news_list'];
  if (newsList is Map && newsList['data'] is Map) {
    final groups = (newsList['data'] as Map)['news'];
    if (groups is List) {
      for (final group in groups.whereType<Map<dynamic, dynamic>>()) {
        final label = _normalizeNewsCategoryLabel(
          group['typeLabel']?.toString() ?? '',
        );
        final rows = group['rows'];
        final items = rows is List
            ? rows
                  .whereType<Map<dynamic, dynamic>>()
                  .map(
                    (item) => NewsItem(
                      title: item['title']?.toString() ?? '',
                      date: _formatNewsDate(item['publishTime']),
                      linkUrl: item['link']?.toString() ?? '',
                    ),
                  )
                  .where((item) => item.title.isNotEmpty)
                  .toList()
            : <NewsItem>[];
        if (label.isNotEmpty && items.isNotEmpty) {
          result.add(NewsCategory(label: label, items: items));
        }
      }
    }
  }

  final notices = data['notice_list'];
  if (result.isEmpty && notices is List) {
    for (final group in notices.whereType<Map<dynamic, dynamic>>()) {
      final label = _normalizeNewsCategoryLabel(
        group['notice_type']?.toString() ?? '',
      );
      final rows = group['notice_detail_list'];
      final items = rows is List
          ? rows
                .whereType<Map<dynamic, dynamic>>()
                .map(
                  (item) => NewsItem(
                    title: item['notice_title']?.toString() ?? '',
                    date: item['notice_time']?.toString() ?? '',
                    linkUrl: item['jump_url']?.toString() ?? '',
                  ),
                )
                .where((item) => item.title.isNotEmpty)
                .toList()
          : <NewsItem>[];
      if (label.isNotEmpty && items.isNotEmpty) {
        result.add(NewsCategory(label: label, items: items));
      }
    }
  }

  final allItems = result.expand((category) => category.items).toList();
  if (allItems.isEmpty || result.any((c) => c.label == '全部')) return result;
  return [NewsCategory(label: '全部', items: allItems), ...result];
}

List<SocialLink> parseSocialLinks(Map<String, dynamic>? data) {
  return parseMediaInfo(data).links;
}

MediaInfo parseMediaInfo(Map<String, dynamic>? data) {
  if (data == null || data['social_media_resource_open'] == false) {
    return MediaInfo(support: _parseSupportContact(data));
  }
  final list = data['social_media_resource_list'];
  final links = list is List
      ? list
            .whereType<Map<dynamic, dynamic>>()
            .map(
              (item) => SocialLink(
                channel: item['social_media_channel']?.toString() ?? '',
                url: item['jump_url']?.toString() ?? '',
                qrUrl: item['qr_img']?.toString() ?? '',
              ),
            )
            .where(
              (item) =>
                  item.channel.isNotEmpty &&
                  (item.url.isNotEmpty || item.qrUrl.isNotEmpty),
            )
            .toList()
      : <SocialLink>[];
  return MediaInfo(links: links, support: _parseSupportContact(data));
}

String _formatNewsDate(dynamic value) {
  if (value == null) return '';
  final text = value.toString();
  final millis = int.tryParse(text);
  final date = millis == null
      ? DateTime.tryParse(text)
      : DateTime.fromMillisecondsSinceEpoch(millis);
  if (date == null) return text;
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}/$month/$day';
}

String _normalizeNewsCategoryLabel(String label) {
  return switch (label.trim()) {
    'すべて' || '全部' => '全部',
    'メンテナンス' => '维护',
    'お知らせ' => '公告',
    'イベント' => '活动',
    _ => label,
  };
}

SupportContact _parseSupportContact(Map<String, dynamic>? data) {
  if (data == null || data['contact_customer_complaint'] != true) {
    return const SupportContact();
  }
  final type = (data['contact_customer_complaint_type'] as num?)?.toInt();
  final webUrl = type == 0
      ? data['web_customer_complaint_url']?.toString() ?? ''
      : '';
  final mailUrl = type == 2
      ? data['mail_customer_complaint_url']?.toString() ?? ''
      : '';
  return SupportContact(
    enabled: webUrl.isNotEmpty || mailUrl.isNotEmpty || type == 1,
    webUrl: webUrl,
    mailUrl: mailUrl,
  );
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
          .whereType<Map<dynamic, dynamic>>()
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
    this.notice = const LauncherNotice(),
    this.configOpen = false,
    this.copyright = '',
    this.privacyPolicy = '',
    this.userAgreement = '',
  });

  final String backgroundImageUrl;
  final String backgroundImageCrc;
  final LauncherNotice notice;
  final bool configOpen;
  final String copyright;
  final String privacyPolicy;
  final String userAgreement;

  factory ClientInfo.fromJson(Map<String, dynamic> json) {
    return ClientInfo(
      backgroundImageUrl: json['launcher_background_img']?.toString() ?? '',
      backgroundImageCrc:
          json['launcher_background_img_crc64']?.toString() ?? '',
      notice: LauncherNotice(
        open: json['notice_pop_open'] == true,
        content: json['notice_content']?.toString() ?? '',
        exitLauncherOpen: json['exit_launcher_open'] == true,
      ),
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
