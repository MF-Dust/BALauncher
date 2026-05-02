import 'dart:ui';

import 'package:flutter/material.dart';

import '../constants.dart';
import '../controller/launcher_controller.dart';
import '../models/launcher_models.dart';
import 'common_widgets.dart';
import 'launcher_theme.dart';

class BottomViews extends StatelessWidget {
  const BottomViews({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: LauncherTheme.durationNormal,
      transitionBuilder: (child, animation) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.2),
            end: Offset.zero,
          ).animate(CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          )),
          child: FadeTransition(opacity: animation, child: child),
        );
      },
      child: _buildView(),
    );
  }

  Widget _buildView() {
    switch (controller.view) {
      case LauncherView.menu:
        return MenuView(key: const ValueKey('menu'), controller: controller);
      case LauncherView.download:
        return DownloadView(key: const ValueKey('download'), controller: controller);
      case LauncherView.progress:
        return ProgressView(key: const ValueKey('progress'), controller: controller);
      case LauncherView.control:
        return ControlView(key: const ValueKey('control'), controller: controller);
    }
  }
}

class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    required this.height,
    required this.reduceEffects,
    this.padding,
  });

  final Widget child;
  final double height;
  final bool reduceEffects;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      width: double.infinity,
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: reduceEffects ? Colors.white.withValues(alpha: 0.95) : LauncherTheme.bgGlass,
        border: const Border(top: BorderSide(color: Color(0x33ffffff), width: 1)),
      ),
      child: child,
    );

    if (reduceEffects) return content;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: content,
      ),
    );
  }
}

class MenuView extends StatelessWidget {
  const MenuView({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      height: 132,
      reduceEffects: controller.reduceEffects,
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '需要空间 ${controller.gameSize}    可用空间 ${controller.freeSpace}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LauncherTheme.themeData.textTheme.bodyMedium?.copyWith(
                          color: LauncherTheme.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    LinkText(
                      text: '选择已安装游戏',
                      onTap: controller.selectInstalledGame,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: () => controller.chooseInstallPath(),
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xfff7f8fa).withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '选择路径',
                          style: LauncherTheme.themeData.textTheme.bodyMedium?.copyWith(
                            color: LauncherTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            controller.gamePath.isEmpty
                                ? '选择路径'
                                : controller.gamePath,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: LauncherTheme.themeData.textTheme.bodyMedium?.copyWith(
                              color: LauncherTheme.textSecondary,
                            ),
                          ),
                        ),
                        Text(
                          '更改',
                          style: LauncherTheme.themeData.textTheme.labelMedium?.copyWith(
                            color: LauncherTheme.textPrimary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 25),
          SizedBox(
            width: 150,
            height: 68,
            child: YellowButton(
              onPressed: () => controller.startDownload(repair: false),
              textStyle: const TextStyle(fontSize: 20),
              child: const Text('安装'),
            ),
          ),
        ],
      ),
    );
  }
}

class ControlView extends StatefulWidget {
  const ControlView({super.key, required this.controller});

  final LauncherController controller;

  @override
  State<ControlView> createState() => _ControlViewState();
}

class _ControlViewState extends State<ControlView> {
  var _siteHover = false;
  var _startHover = false;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final content = Container(
      width: double.infinity,
      height: 165,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, 0.33, 1],
          colors: [Colors.transparent, Color(0x74000000), Color(0xa8000000)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(24, 29, 24, 32),
      child: Stack(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ImageButton(
                asset: _siteHover ? siteButtonHoverAsset : siteButtonAsset,
                onHover: (value) => setState(() => _siteHover = value),
                onTap: controller.openOfficialWebsite,
              ),
              const SizedBox(width: 20),
              ImageButton(
                asset: _startHover ? startButtonHoverAsset : startButtonAsset,
                onHover: (value) => setState(() => _startHover = value),
                onTap: controller.startGame,
              ),
            ],
          ),
          Positioned(
            right: 16,
            bottom: -20,
            child: Text(
              '版本 ${controller.gameVersion}',
              style: LauncherTheme.textNum.copyWith(
                color: Colors.white.withValues(alpha: 0.5),
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );

    if (controller.reduceEffects) return content;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 2, sigmaY: 2), // Lighter blur for control view
        child: content,
      ),
    );
  }
}

class DownloadView extends StatelessWidget {
  const DownloadView({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final progress = controller.downloadProgress;
    final loading = controller.task.state == DownloadState.loading;
    return GlassContainer(
      height: 132,
      reduceEffects: controller.reduceEffects,
      padding: const EdgeInsets.fromLTRB(40, 32, 40, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            loading
                ? '正在准备下载资源'
                : '正在下载游戏资源 ${progress.progress}% (${progress.downloadedSize}/${progress.totalSize})',
            style: LauncherTheme.themeData.textTheme.bodyLarge?.copyWith(
              color: LauncherTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    ProgressBar(
                      progress: progress.progress.toDouble(),
                      striped: controller.task.active,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '速度 ${progress.speed}    剩余时间 ${progress.remaining}',
                          style: LauncherTheme.textNum.copyWith(
                            color: LauncherTheme.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '版本 ${controller.gameVersion}',
                          style: LauncherTheme.textNum.copyWith(
                            color: LauncherTheme.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              if (loading)
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xffa5a8b3),
                  ),
                )
              else
                ActionIcon(
                  onTap: controller.task.state == DownloadState.paused
                      ? controller.resumeDownload
                      : controller.pauseDownload,
                  icon: controller.task.state == DownloadState.paused
                      ? Icons.play_arrow
                      : Icons.pause,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class ProgressView extends StatelessWidget {
  const ProgressView({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final progress = controller.installProgress;
    return GlassContainer(
      height: 132,
      reduceEffects: controller.reduceEffects,
      padding: const EdgeInsets.fromLTRB(40, 32, 40, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_stageLabel(progress.stage)} ${progress.progress <= 0 ? '' : '(${progress.progress.toStringAsFixed(2)}%)'}',
            style: LauncherTheme.themeData.textTheme.bodyLarge?.copyWith(
              color: LauncherTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    ProgressBar(
                      progress: progress.progress.clamp(0, 100),
                      striped: progress.stage != ProgressStage.done,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          progress.speed.isNotEmpty
                              ? '解压速度 ${progress.speed}    剩余时间 ${progress.remaining}'
                              : '',
                          style: LauncherTheme.textNum.copyWith(
                            color: LauncherTheme.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '版本 ${controller.gameVersion}',
                          style: LauncherTheme.textNum.copyWith(
                            color: LauncherTheme.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xffa5a8b3),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _stageLabel(ProgressStage stage) {
    if (controller.uninstalling) return '正在卸载，请稍候';
    return switch (stage) {
      ProgressStage.updateTips => '正在获取更新信息',
      ProgressStage.updateCheck => '正在检查更新文件',
      ProgressStage.repairCheck => '正在检查本地资源',
      ProgressStage.repairConfirm => '正在确认修复文件',
      ProgressStage.checkGame => '正在校验文件',
      ProgressStage.installGame => '正在安装游戏',
      ProgressStage.done => '完成',
      ProgressStage.error => '错误',
      ProgressStage.idle => '处理中',
    };
  }
}
