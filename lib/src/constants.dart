const appTitle = 'BALauncher';
const displayGameName = 'Blue Archive JP';
const gameTag = 'BlueArchive_JP';
const gameDirectoryName = 'BlueArchive_JP';
const yostarRootName = 'YostarGames';
const manifestFileName = 'manifest.json';
const gameConfigFileName = 'game-launcher-config.json';
const clickCodeFileName = 'clickCode';
const launcherApiBaseUrl = 'https://api-launcher-jp.yo-star.com';
const officialWebsiteUrl = 'https://bluearchive.jp';

/// MD5 salt used to sign requests to the official Yostar launcher API.
///
/// The default value matches the salt shipped with Yostar's own desktop
/// launcher and is therefore not secret in any meaningful sense — every
/// reverse-engineered Yostar launcher contains it.
///
/// Build-time override: pass `--dart-define=LAUNCHER_AUTH_SALT=<hex>` when
/// you want a different value (for example, for a forked CDN). The default
/// keeps day-one builds working without any extra flags.
const launcherAuthSalt = String.fromEnvironment(
  'LAUNCHER_AUTH_SALT',
  defaultValue: 'DE7108E9B2842FD460F4777702727869',
);

const originalCdnHost = 'launcher-pkg-ba-jp.yo-star.com';
const replacementCdnHost = 'launcher-pkg-ba-jp.bluearchive.cafe';

const mainWindowWidth = 1280.0;
const mainWindowHeight = 734.0;

const backgroundAsset = 'assets/bg-7b36e4e0.png';
const fallbackUpdateBackgroundAsset = 'assets/bg-e39b1c97.png';
const startButtonAsset = 'assets/btn_start-b353e68f.png';
const startButtonHoverAsset = 'assets/btn_start_h-a0fdb2a2.png';
const siteButtonAsset = 'assets/btn_site-4c6ed9f1.png';
const siteButtonHoverAsset = 'assets/btn_site_h-d7121448.png';
const trayIconAsset = 'assets/build.ico';
const notificationAsset = 'assets/notification-8be8201c.png';
const mediaXAsset = 'assets/media_x.svg';
const mediaYoutubeAsset = 'assets/media_youtube.svg';
const mediaReportAsset = 'assets/media_report.svg';
