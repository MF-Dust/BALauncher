import 'package:flutter/material.dart';

import '../constants.dart';
import '../controller/launcher_controller.dart';
import '../models/launcher_models.dart';
import 'common_widgets.dart';
import 'launcher_theme.dart';

Future<void> showSettingsDialog(
  BuildContext context,
  LauncherController controller,
) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Settings',
    barrierColor: Colors.black54,
    transitionDuration: LauncherTheme.durationNormal,
    pageBuilder: (context, animation, secondaryAnimation) {
      return SettingsDialog(controller: controller);
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      return ScaleTransition(
        scale: Tween<double>(begin: 0.95, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: FadeTransition(opacity: animation, child: child),
      );
    },
  );
}

/// Single-page, scrollable settings dialog.
///
/// The dialog is intentionally a flat list of grouped sections rather than a
/// tabbed layout: it lets us surface every setting in a single pass (e.g. for
/// widget tests) and avoids hiding the Proton section behind a Linux-only tab
/// gate. Sections are AnimatedBuilder-bound so changes propagate without
/// rebuilding the rest of the launcher shell.
class SettingsDialog extends StatelessWidget {
  const SettingsDialog({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Container(
        width: 720,
        height: 600,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 24,
              offset: Offset(0, 12),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            return Column(
              children: [
                _Header(),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _GameInfoSection(controller: controller),
                        const SizedBox(height: 16),
                        _LaunchSection(controller: controller),
                        const SizedBox(height: 16),
                        _NetworkSection(controller: controller),
                        const SizedBox(height: 16),
                        _AppearanceSection(controller: controller),
                        const SizedBox(height: 16),
                        _MaintenanceSection(controller: controller),
                        const SizedBox(height: 16),
                        _ProtonSection(controller: controller),
                        const SizedBox(height: 16),
                        _AboutSection(controller: controller),
                      ],
                    ),
                  ),
                ),
                _Footer(controller: controller),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ============================================================================
// Header / Footer
// ============================================================================

class _Header extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: LauncherTheme.bgSurface,
        border: Border(bottom: BorderSide(color: Color(0xffeaeaea))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '设置',
            style: LauncherTheme.themeData.textTheme.titleMedium?.copyWith(
              color: LauncherTheme.textPrimary,
              fontSize: 18,
            ),
          ),
          HeaderButton(
            icon: Icons.close,
            isClose: true,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: LauncherTheme.bgSurface,
        border: Border(top: BorderSide(color: Color(0xffeaeaea))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '当前启动器版本：${controller.clientVersion}',
            style: LauncherTheme.themeData.textTheme.bodyMedium?.copyWith(
              color: LauncherTheme.textSecondary,
            ),
          ),
          if (controller.updateConfigured)
            LinkText(
              text: '检查启动器更新',
              onTap: controller.checkLauncherUpdate,
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// 1. Game info
// ============================================================================

class _GameInfoSection extends StatelessWidget {
  const _GameInfoSection({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return _SectionGroup(
      title: '游戏信息',
      children: [
        _SettingsRow(
          title: '当前游戏版本',
          trailing: Text(
            controller.gameVersion.isEmpty ? '未安装' : controller.gameVersion,
            style: LauncherTheme.textNum.copyWith(
              color: LauncherTheme.textSecondary,
            ),
          ),
        ),
        _SettingsRow(
          title: '游戏启动路径',
          subtitle: controller.gamePath.isEmpty ? '未选择' : controller.gamePath,
          trailing: SecondaryButton(
            onPressed: controller.chooseInstallPath,
            child: const Text('更改'),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 2. Close behavior + window
// ============================================================================

class _LaunchSection extends StatelessWidget {
  const _LaunchSection({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return _SectionGroup(
      title: '启动与窗口',
      children: [
        _SettingsRow(
          title: '关闭行为',
          subtitle: '点击窗口右上角关闭按钮时的行为',
          trailing: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'minimize', label: Text('最小化到托盘')),
              ButtonSegment(value: 'exit', label: Text('退出程序')),
            ],
            selected: {controller.closeChoice},
            onSelectionChanged: (set) => controller.setCloseChoice(set.first),
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 3. Network
// ============================================================================

class _NetworkSection extends StatelessWidget {
  const _NetworkSection({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return _SectionGroup(
      title: '网络',
      children: [
        _SettingsRow(
          title: '资源来源',
          subtitle: '下载游戏更新和资源的服务器节点',
          trailing: SegmentedButton<CdnSource>(
            segments: const [
              ButtonSegment(value: CdnSource.localized, label: Text('官方')),
              ButtonSegment(value: CdnSource.original, label: Text('汉化')),
            ],
            selected: {controller.cdnSource},
            onSelectionChanged: (set) => controller.setCdnSource(set.first),
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
          ),
        ),
        _SettingsRow(
          title: '代理',
          subtitle: '启动器本身的 HTTP/HTTPS 请求代理设置',
          trailing: SegmentedButton<ProxyMode>(
            segments: const [
              ButtonSegment(value: ProxyMode.direct, label: Text('直连')),
              ButtonSegment(value: ProxyMode.system, label: Text('系统代理')),
            ],
            selected: {controller.proxyMode},
            onSelectionChanged: (set) => controller.setProxyMode(set.first),
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 4. Appearance
// ============================================================================

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return _SectionGroup(
      title: '外观与性能',
      children: [
        _SettingsRow(
          title: '减少视觉效果',
          subtitle: '关闭毛玻璃等 GPU 密集型效果，提升低配设备的流畅度',
          trailing: Switch(
            value: controller.reduceEffects,
            onChanged: controller.setReduceEffects,
            activeThumbColor: LauncherTheme.primary,
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 5. Maintenance (update / repair / uninstall)
// ============================================================================

class _MaintenanceSection extends StatelessWidget {
  const _MaintenanceSection({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final hasGame = controller.hasGame;
    final updateAvailable = controller.gameUpdateAvailable;

    return _SectionGroup(
      title: '游戏维护',
      children: [
        if (hasGame && updateAvailable)
          _SettingsRow(
            title: '更新游戏',
            subtitle:
                '当前 ${controller.gameVersion} → 最新 ${controller.latestGameVersion}',
            trailing: SecondaryButton(
              onPressed: () => controller.startDownload(repair: false),
              child: const Text('立即更新'),
            ),
          ),
        _SettingsRow(
          title: '完整修复',
          subtitle: '校验所有游戏文件并恢复损坏内容',
          trailing: SecondaryButton(
            onPressed: hasGame
                ? () => controller.startDownload(repair: true)
                : () {},
            child: const Text('修复'),
          ),
        ),
        _SettingsRow(
          title: '卸载游戏',
          subtitle: '清除所有游戏文件及本地数据',
          trailing: LinkText(
            text: '卸载',
            color: LauncherTheme.error,
            onTap: hasGame ? controller.uninstall : () {},
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 6. Proton (Linux)
// ============================================================================

class _ProtonSection extends StatelessWidget {
  const _ProtonSection({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    if (!controller.protonSupported) {
      return _SectionGroup(
        title: 'Proton（Linux）',
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Text(
              'Proton 仅在 Linux 上可用，当前系统不支持。',
              style: LauncherTheme.themeData.textTheme.bodyMedium?.copyWith(
                color: LauncherTheme.textSecondary,
              ),
            ),
          ),
        ],
      );
    }

    return _SectionGroup(
      title: 'Proton（Linux）',
      children: [
        _SettingsRow(
          title: '版本提供方',
          subtitle: '选择从哪里获取 Proton 版本',
          trailing: SegmentedButton<ProtonProvider>(
            segments: const [
              ButtonSegment(
                value: ProtonProvider.dwproton,
                label: Text('DWProton'),
              ),
              ButtonSegment(
                value: ProtonProvider.protonGe,
                label: Text('GE-Proton'),
              ),
              ButtonSegment(
                value: ProtonProvider.local,
                label: Text('本地'),
              ),
            ],
            selected: {controller.protonProvider},
            onSelectionChanged: (set) =>
                controller.refreshProtonReleases(set.first),
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
          ),
        ),
        if (!controller.umuAvailable)
          _SettingsRow(
            title: 'umu 状态',
            subtitle: '未检测到 umu-run，将使用直接 Proton 启动；建议安装 umu-launcher。',
            trailing: const SizedBox.shrink(),
          ),
        _SettingsRow(
          title: 'Wine 前缀路径',
          subtitle: controller.protonPrefixPath.isEmpty
              ? '使用默认 prefix'
              : controller.protonPrefixPath,
          trailing: SecondaryButton(
            onPressed: controller.chooseProtonPrefix,
            child: const Text('更改'),
          ),
        ),
        if (controller.protonProvider == ProtonProvider.local)
          _SettingsRow(
            title: '本地 Proton 路径',
            subtitle: controller.protonLocalPath.isEmpty
                ? '尚未选择'
                : controller.protonLocalPath,
            trailing: SecondaryButton(
              onPressed: controller.chooseLocalProton,
              child: const Text('选择'),
            ),
          )
        else
          _ProtonReleaseList(controller: controller),
        if (controller.protonInstalls.isNotEmpty)
          _ProtonInstalledList(controller: controller),
        if (controller.protonTask.active ||
            controller.protonTask.state == ProtonTaskState.refreshing)
          _ProtonTaskRow(controller: controller),
      ],
    );
  }
}

class _ProtonReleaseList extends StatelessWidget {
  const _ProtonReleaseList({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final releases = controller.protonReleases;
    if (releases.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Text(
          '正在获取 Proton 版本信息…',
          style: LauncherTheme.themeData.textTheme.bodySmall?.copyWith(
            color: LauncherTheme.textSecondary,
          ),
        ),
      );
    }
    final installedIds = controller.protonInstalls
        .map((install) => install.id)
        .toSet();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '可下载的 Proton 版本',
            style: LauncherTheme.themeData.textTheme.labelMedium?.copyWith(
              color: LauncherTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          for (final release in releases.take(8))
            _ProtonReleaseTile(
              release: release,
              installed: installedIds.contains(release.id),
              busy: controller.protonTask.active,
              onInstall: () => controller.installProton(release),
            ),
        ],
      ),
    );
  }
}

class _ProtonReleaseTile extends StatelessWidget {
  const _ProtonReleaseTile({
    required this.release,
    required this.installed,
    required this.busy,
    required this.onInstall,
  });

  final ProtonRelease release;
  final bool installed;
  final bool busy;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final sizeMb = release.sizeBytes / 1024 / 1024;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  release.displayName,
                  style: LauncherTheme.themeData.textTheme.bodyMedium?.copyWith(
                    color: LauncherTheme.textPrimary,
                  ),
                ),
                Text(
                  '${sizeMb.toStringAsFixed(1)} MB',
                  style: LauncherTheme.themeData.textTheme.bodySmall?.copyWith(
                    color: LauncherTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (installed)
            const Icon(Icons.check_circle, color: Colors.green, size: 20)
          else
            SecondaryButton(
              onPressed: busy ? () {} : onInstall,
              child: const Text('下载'),
            ),
        ],
      ),
    );
  }
}

class _ProtonInstalledList extends StatelessWidget {
  const _ProtonInstalledList({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '已安装的 Proton',
            style: LauncherTheme.themeData.textTheme.labelMedium?.copyWith(
              color: LauncherTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: controller.selectedProtonId,
            onChanged: (value) {
              if (value != null) controller.selectProton(value);
            },
            child: Column(
              children: [
                for (final install in controller.protonInstalls)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Radio<String>(value: install.id),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                install.displayName,
                                style: LauncherTheme
                                    .themeData
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: LauncherTheme.textPrimary,
                                    ),
                              ),
                              Text(
                                install.path,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: LauncherTheme
                                    .themeData
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: LauncherTheme.textSecondary,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        if (!install.local)
                          IconButton(
                            tooltip: '删除',
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: controller.protonTask.active
                                ? null
                                : () => controller.removeProton(install),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProtonTaskRow extends StatelessWidget {
  const _ProtonTaskRow({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final task = controller.protonTask;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            task.message.isEmpty ? '处理中…' : task.message,
            style: LauncherTheme.themeData.textTheme.bodySmall?.copyWith(
              color: LauncherTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: task.progress <= 0 ? null : task.progress / 100,
            backgroundColor: const Color(0xffeaeaea),
            valueColor: const AlwaysStoppedAnimation(LauncherTheme.primary),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: SecondaryButton(
              onPressed: controller.cancelProtonInstall,
              child: const Text('取消'),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 7. About
// ============================================================================

class _AboutSection extends StatelessWidget {
  const _AboutSection({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: LauncherTheme.secondary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.apps, size: 28, color: Colors.white),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appTitle,
                  style: LauncherTheme.themeData.textTheme.titleMedium?.copyWith(
                    color: LauncherTheme.textPrimary,
                  ),
                ),
                Text(
                  '版本 ${controller.clientVersion}',
                  style: LauncherTheme.textNum.copyWith(
                    color: LauncherTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ];

    if (controller.aboutCopyright.isNotEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            controller.aboutCopyright,
            style: LauncherTheme.themeData.textTheme.bodySmall?.copyWith(
              color: LauncherTheme.textSecondary,
            ),
          ),
        ),
      );
    }

    children.add(
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Wrap(
          spacing: 24,
          runSpacing: 8,
          children: [
            if (controller.aboutProtocol.isNotEmpty)
              LinkText(
                text: '服务条款',
                onTap: () =>
                    controller.openExternalUrl(controller.aboutProtocol),
              ),
            if (controller.aboutPrivacy.isNotEmpty)
              LinkText(
                text: '隐私政策',
                onTap: () =>
                    controller.openExternalUrl(controller.aboutPrivacy),
              ),
            LinkText(
              text: '开源许可',
              onTap: () => showLicensePage(
                context: context,
                applicationName: appTitle,
                applicationVersion: controller.clientVersion,
              ),
            ),
          ],
        ),
      ),
    );

    return _SectionGroup(title: '关于', children: children);
  }
}

// ============================================================================
// Helpers
// ============================================================================

class _SectionGroup extends StatelessWidget {
  const _SectionGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: LauncherTheme.themeData.textTheme.titleSmall?.copyWith(
              color: LauncherTheme.primary,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: LauncherTheme.bgCard,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xfff0f0f0)),
          ),
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1)
                  const Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: Color(0xffeaeaea),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.title,
    this.subtitle,
    required this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: LauncherTheme.themeData.textTheme.bodyMedium?.copyWith(
                    color: LauncherTheme.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: LauncherTheme.themeData.textTheme.bodySmall
                        ?.copyWith(color: LauncherTheme.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 16),
          trailing,
        ],
      ),
    );
  }
}
