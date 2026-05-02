import 'package:flutter/material.dart';

import '../constants.dart';
import '../models/launcher_models.dart';
import 'common_widgets.dart';
import 'launcher_theme.dart';

Future<LauncherDialogAction> showLauncherDialog(
  BuildContext context,
  LauncherDialogRequest request,
) async {
  final result = await showGeneralDialog<LauncherDialogAction>(
    context: context,
    barrierDismissible: request.closeable,
    barrierLabel: request.title,
    barrierColor: Colors.black54,
    transitionDuration: LauncherTheme.durationNormal,
    pageBuilder: (context, animation, secondaryAnimation) {
      return _LauncherMessageDialog(request: request);
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final scaleAnimation = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
      );
      final fadeAnimation = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOut,
      );
      return ScaleTransition(
        scale: Tween<double>(begin: 0.9, end: 1.0).animate(scaleAnimation),
        child: FadeTransition(
          opacity: fadeAnimation,
          child: child,
        ),
      );
    },
  );
  return result ?? request.closeAction;
}

class _LauncherMessageDialog extends StatelessWidget {
  const _LauncherMessageDialog({required this.request});

  final LauncherDialogRequest request;

  @override
  Widget build(BuildContext context) {
    final isNotice = request.style == LauncherDialogStyle.notice;
    final width = isNotice ? 610.0 : 400.0;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Stack(
        children: [
          Container(
            width: width,
            padding: EdgeInsets.fromLTRB(24, isNotice ? 24 : 32, 24, 24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 16,
                  offset: Offset(0, 8),
                )
              ],
            ),
            child: isNotice ? _noticeBody(context) : _messageBody(context),
          ),
          if (request.closeable)
            Positioned(
              right: 8,
              top: 8,
              child: IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.pop(context, request.closeAction),
                icon: const Icon(Icons.close, size: 20),
              ),
            ),
        ],
      ),
    );
  }

  Widget _noticeBody(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          top: -24,
          right: -24,
          child: Opacity(
            opacity: 0.95,
            child: Image.asset(notificationAsset, width: 180),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: LauncherTheme.secondary,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(Icons.campaign, color: Colors.black),
                ),
                const SizedBox(width: 20),
                Text(
                  request.title,
                  style: LauncherTheme.themeData.textTheme.titleLarge?.copyWith(
                    color: Colors.black,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              constraints: const BoxConstraints(minHeight: 200, maxHeight: 328),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xfff8f8fa),
                borderRadius: BorderRadius.circular(4),
              ),
              child: SingleChildScrollView(
                child: Text(
                  request.content,
                  style: LauncherTheme.themeData.textTheme.bodyMedium?.copyWith(
                    color: const Color(0xff868686),
                    height: 1.55,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: YellowButton(
                onPressed: () => Navigator.pop(context, request.confirmAction),
                child: Text(request.confirmText),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _messageBody(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: request.style == LauncherDialogStyle.mini ? 28 : 46,
          height: request.style == LauncherDialogStyle.mini ? 28 : 46,
          decoration: BoxDecoration(
            color: LauncherTheme.secondary,
            borderRadius: BorderRadius.circular(
              request.style == LauncherDialogStyle.mini ? 2 : 4,
            ),
          ),
          child: const Icon(Icons.info, color: Color(0xff675700), size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                request.title,
                style: LauncherTheme.themeData.textTheme.titleMedium?.copyWith(
                  height: 1.35,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                request.content,
                style: LauncherTheme.themeData.textTheme.bodySmall?.copyWith(
                  color: const Color(0xff6a6a6a),
                  height: 1.35,
                ),
              ),
              if (request.highlightContent.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0x1fe84a4a),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    request.highlightContent,
                    style: LauncherTheme.themeData.textTheme.labelSmall?.copyWith(
                      color: LauncherTheme.error,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (request.cancelText != null)
                    SecondaryButton(
                      onPressed: () =>
                          Navigator.pop(context, request.cancelAction),
                      child: Text(request.cancelText!),
                    ),
                  if (request.cancelText != null) const SizedBox(width: 16),
                  YellowButton(
                    onPressed: () =>
                        Navigator.pop(context, request.confirmAction),
                    child: Text(request.confirmText),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
