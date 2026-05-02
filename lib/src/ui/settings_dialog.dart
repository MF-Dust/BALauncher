import 'dart:io';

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
  return showGeneralDialog(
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

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key, required this.controller});

  final LauncherController controller;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  int _currentTab = 0;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Container(
        width: 800,
        height: 520,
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
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildSidebar(),
                  Container(width: 1, color: const Color(0xffeaeaea)),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: LauncherTheme.durationFast,
                      child: _buildContent(_currentTab),
                    ),
                  ),
                ],
              ),
            ),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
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

  Widget _buildSidebar() {
    return Container(
      width: 180,
      color: LauncherTheme.bgSurface,
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TabItem(
            icon: Icons.videogame_asset,
            label: '游戏',
            selected: _currentTab == 0,
            onTap: () => setState(() => _currentTab = 0),
          ),
          _TabItem(
            icon: Icons.settings,
            label: '通用',
            selected: _currentTab == 1,
            onTap: () => setState(() => _currentTab = 1),
          ),
          _TabItem(
            icon: Icons.language,
            label: '网络',
            selected: _currentTab == 2,
            onTap: () => setState(() => _currentTab = 2),
          ),
          if (Platform.isLinux)
            _TabItem(
              icon: Icons.build,
              label: '高级 (Proton)',
              selected: _currentTab == 3,
              onTap: () => setState(() => _currentTab = 3),
            ),
          _TabItem(
            icon: Icons.info_outline,
            label: '关于',
            selected: _currentTab == 4,
            onTap: () => setState(() => _currentTab = 4),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(int tabIndex) {
    switch (tabIndex) {
      case 0:
        return _GameTab(key: const ValueKey(0), controller: widget.controller);
      case 1:
        return _GeneralTab(
          key: const ValueKey(1),
          controller: widget.controller,
        );
      case 2:
        return _NetworkTab(
          key: const ValueKey(2),
          controller: widget.controller,
        );
      case 3:
        return _AdvancedTab(
          key: const ValueKey(3),
          controller: widget.controller,
        );
      case 4:
        return _AboutTab(key: const ValueKey(4), controller: widget.controller);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildFooter() {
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
            '当前启动器版本：${widget.controller.clientVersion}',
            style: LauncherTheme.themeData.textTheme.bodyMedium?.copyWith(
              color: LauncherTheme.textSecondary,
            ),
          ),
          LinkText(
            text: '检查启动器更新',
            onTap: widget.controller.checkLauncherUpdate,
          ),
        ],
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: selected ? const Color(0xffe8edf5) : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: selected ? LauncherTheme.primary : Colors.transparent,
              width: 4,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: selected
                  ? LauncherTheme.primary
                  : LauncherTheme.textSecondary,
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: LauncherTheme.themeData.textTheme.labelMedium?.copyWith(
                color: selected
                    ? LauncherTheme.textPrimary
                    : LauncherTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// Tabs
// ============================================================================

class _GameTab extends StatelessWidget {
  const _GameTab({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _SettingsGroup(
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
              subtitle: controller.gamePath.isEmpty
                  ? '未选择'
                  : controller.gamePath,
              trailing: SecondaryButton(
                onPressed: controller.chooseInstallPath,
                child: const Text('更改'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _SettingsGroup(
          title: '维护与修复',
          children: [
            _SettingsRow(
              title: '修复游戏',
              subtitle: '检查并修复损坏的游戏资源',
              trailing: SecondaryButton(
                onPressed: () => controller.startDownload(repair: true),
                child: const Text('修复'),
              ),
            ),
            _SettingsRow(
              title: '卸载游戏',
              subtitle: '清除所有游戏文件及本地数据',
              trailing: LinkText(
                text: '卸载游戏',
                color: LauncherTheme.error,
                onTap: controller.uninstall,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _GeneralTab extends StatelessWidget {
  const _GeneralTab({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _SettingsGroup(
          title: '启动与窗口',
          children: [
            _SettingsRow(
              title: '关闭主面板时',
              trailing: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'minimize', label: Text('最小化到托盘')),
                  ButtonSegment(value: 'exit', label: Text('退出程序')),
                ],
                selected: {controller.closeChoice},
                onSelectionChanged: (set) =>
                    controller.setCloseChoice(set.first),
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _SettingsGroup(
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
        ),
      ],
    );
  }
}

class _NetworkTab extends StatelessWidget {
  const _NetworkTab({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _SettingsGroup(
          title: '下载设置',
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
              title: '代理模式',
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
        ),
      ],
    );
  }
}

class _AdvancedTab extends StatelessWidget {
  const _AdvancedTab({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        _SettingsGroup(
          title: 'Proton 设置 (Linux)',
          children: [
            _SettingsRow(
              title: '版本提供方',
              trailing: SegmentedButton<ProtonProvider>(
                segments: const [
                  ButtonSegment(
                    value: ProtonProvider.dwproton,
                    label: Text('dwproton'),
                  ),
                  ButtonSegment(
                    value: ProtonProvider.protonGe,
                    label: Text('GE-Proton'),
                  ),
                ],
                selected: {controller.protonProvider},
                onSelectionChanged: (set) =>
                    controller.refreshProtonReleases(set.first),
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
              ),
            ),
            _SettingsRow(
              title: '已安装的 Proton 版本',
              subtitle: '游戏兼容层，选择以应用。',
              trailing: const SizedBox.shrink(),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: _ProtonList(controller: controller),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProtonList extends StatelessWidget {
  const _ProtonList({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final propons = controller.protonReleases;
    if (propons.isEmpty) {
      return const Text(
        '正在获取 Proton 版本信息...',
        style: TextStyle(color: Colors.grey),
      );
    }
    return Column(
      children: propons.map((proton) {
        final isInstalled =
            controller.protonLocalPath == proton.id; // basic check
        return RadioListTile<String>(
          title: Text(proton.displayName),
          subtitle: Text(
            'Size: ${(proton.sizeBytes / 1024 / 1024).toStringAsFixed(1)} MB',
          ),
          value: proton.id,
          // ignore: deprecated_member_use
          groupValue: controller.selectedProtonId,
          // ignore: deprecated_member_use
          onChanged: (val) {
            if (val != null) controller.selectProton(val);
          },
          secondary: isInstalled
              ? const Icon(Icons.check_circle, color: Colors.green)
              : IconButton(
                  icon: const Icon(Icons.download),
                  onPressed: () => controller.installProton(proton),
                ),
        );
      }).toList(),
    );
  }
}

class _AboutTab extends StatelessWidget {
  const _AboutTab({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: LauncherTheme.secondary,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.apps, size: 40, color: Colors.white),
          ),
          const SizedBox(height: 24),
          Text(appTitle, style: LauncherTheme.themeData.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Version ${controller.clientVersion}',
            style: LauncherTheme.textNum.copyWith(
              color: LauncherTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 40),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              LinkText(text: '服务条款', onTap: () {}),
              const SizedBox(width: 24),
              LinkText(text: '隐私政策', onTap: () {}),
              const SizedBox(width: 24),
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
        ],
      ),
    );
  }
}

// ============================================================================
// Helpers
// ============================================================================

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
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
              for (int i = 0; i < children.length; i++) ...[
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
