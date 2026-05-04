import '../models/launcher_models.dart';

/// All user-facing Simplified Chinese strings used by the launcher's
/// dialog queue.
///
/// Kept in one place for two reasons:
///
/// * The controller used to inline 100+ lines of `_queueDialog(...)` calls,
///   each repeating identical confirm/cancel labels. Pulling the templates
///   out collapsed the error-routing branch from a `switch` of bespoke
///   dialog construction into a flat lookup table.
/// * It puts every translatable string a single import away from the future
///   localization pass — moving to `intl` later is a mechanical follow-up.
class LauncherStrings {
  LauncherStrings._();

  // Common labels
  static const tipTitle = '提示';
  static const noticeTitle = '公告';
  static const okConfirm = '确认';
  static const cancel = '取消';
  static const retry = '重试';

  // Notice dialog (server push)
  static const noticeKnown = '我已知晓';
  static const noticeKnownAndExit = '我已知晓，退出启动器';

  // Need-update prompt
  static const needUpdateContent = '启动游戏前需要先更新。';
  static const needUpdateConfirm = '更新';

  // Damaged game prompt (from startGame)
  static const damagedContent = '游戏文件已损坏，请先尝试快速修复。';
  static const damagedConfirm = '快速修复';

  // Uninstall result
  static const uninstallDone = '游戏已卸载。';
}

/// Concrete dialog content + button labels for a given [LauncherErrorKind].
class LauncherErrorTemplate {
  const LauncherErrorTemplate({
    required this.content,
    this.confirmText = LauncherStrings.okConfirm,
    this.cancelText,
    this.confirmAction = LauncherDialogAction.none,
    this.closeable = false,
  });

  final String content;
  final String confirmText;
  final String? cancelText;
  final LauncherDialogAction confirmAction;
  final bool closeable;
}

/// Lookup from launcher error kind to the dialog the user should see.
///
/// Errors that should NOT raise a dialog (e.g. `LauncherErrorKind.none`,
/// `damaged`, `updateRequired`) are intentionally omitted; the controller
/// handles those flows separately.
const Map<LauncherErrorKind, LauncherErrorTemplate> launcherErrorTemplates = {
  LauncherErrorKind.noSpace: LauncherErrorTemplate(
    content: '磁盘空间不足，请清理目标磁盘后重试。',
  ),
  LauncherErrorKind.network: LauncherErrorTemplate(
    content: '网络错误，请检查网络设置后重试。',
    confirmText: LauncherStrings.retry,
    cancelText: LauncherStrings.cancel,
    confirmAction: LauncherDialogAction.retryDownload,
  ),
  LauncherErrorKind.downloadFailed: LauncherErrorTemplate(
    content: '网络错误，请检查网络设置后重试。',
    confirmText: LauncherStrings.retry,
    cancelText: LauncherStrings.cancel,
    confirmAction: LauncherDialogAction.retryDownload,
  ),
  LauncherErrorKind.manifest: LauncherErrorTemplate(
    content: '请求游戏更新资源失败。',
    confirmText: LauncherStrings.retry,
    cancelText: LauncherStrings.cancel,
    confirmAction: LauncherDialogAction.retryDownload,
  ),
  LauncherErrorKind.noGame: LauncherErrorTemplate(
    content: '未找到游戏文件，请检查选择的路径。',
    closeable: true,
  ),
  LauncherErrorKind.uninstallRunning: LauncherErrorTemplate(
    content: '游戏正在运行，卸载失败。',
    closeable: true,
  ),
  LauncherErrorKind.launcherUpdateUnavailable: LauncherErrorTemplate(
    content: '暂未配置启动器更新源。',
    closeable: true,
  ),
  LauncherErrorKind.protonUnavailable: LauncherErrorTemplate(
    content: '请先在设置中安装或选择可用的 Proton。',
    closeable: true,
  ),
  LauncherErrorKind.protonDownloadFailed: LauncherErrorTemplate(
    content: 'Proton 下载失败，请检查网络后重试。',
    closeable: true,
  ),
  LauncherErrorKind.protonChecksumFailed: LauncherErrorTemplate(
    content: 'Proton 校验失败，请重新下载。',
    closeable: true,
  ),
  LauncherErrorKind.protonExtractFailed: LauncherErrorTemplate(
    content: 'Proton 安装失败，请确认系统已安装 tar 并重试。',
    closeable: true,
  ),
  LauncherErrorKind.umuUnavailable: LauncherErrorTemplate(
    content: '未检测到 umu-run，将使用直接 Proton 启动。',
    closeable: true,
  ),
  LauncherErrorKind.system: LauncherErrorTemplate(
    content: '系统错误，请检查文件权限后重试。',
    closeable: true,
  ),
  LauncherErrorKind.uninstallFailed: LauncherErrorTemplate(
    content: '系统错误，请检查文件权限后重试。',
    closeable: true,
  ),
};
