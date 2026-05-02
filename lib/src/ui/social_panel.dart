import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../constants.dart';
import '../controller/launcher_controller.dart';
import '../models/launcher_models.dart';
import 'launcher_theme.dart';

class SocialPanel extends StatelessWidget {
  const SocialPanel({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final links = [
      ...controller.socialLinks,
      if (controller.supportContact.enabled)
        SocialLink(
          channel: 'Support',
          url: controller.supportContact.launchUrl,
        ),
    ];
    if (links.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < links.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _SocialIconButton(
              item: links[i],
              index: i,
              onTap: () => controller.openExternalUrl(links[i].url),
            ),
          ),
      ],
    );
  }
}

class _SocialIconButton extends StatefulWidget {
  const _SocialIconButton({
    required this.item,
    required this.index,
    required this.onTap,
  });

  final SocialLink item;
  final int index;
  final VoidCallback onTap;

  @override
  State<_SocialIconButton> createState() => _SocialIconButtonState();
}

class _SocialIconButtonState extends State<_SocialIconButton> {
  bool _isHover = false;

  @override
  Widget build(BuildContext context) {
    final hasQr = widget.item.qrUrl.isNotEmpty;
    final iconAsset = _getIconAsset(widget.item.channel);
    return MouseRegion(
      cursor: widget.item.url.isNotEmpty || hasQr
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _isHover = true),
      onExit: (_) => setState(() => _isHover = false),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          InkWell(
            key: ValueKey('social-icon-${widget.item.channel}'),
            mouseCursor: widget.item.url.isNotEmpty || hasQr
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onTap: widget.item.url.isEmpty ? null : widget.onTap,
            child: AnimatedContainer(
              duration: LauncherTheme.durationFast,
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: _isHover
                      ? const Color(0xffdec774)
                      : const Color(0x99dec774),
                ),
                boxShadow: _isHover
                    ? const [
                        BoxShadow(
                          color: Color(0x66dec774),
                          blurRadius: 8,
                          spreadRadius: 2,
                        )
                      ]
                    : [],
              ),
              child: iconAsset == null
                  ? Icon(
                      _getFallbackIcon(widget.item.channel),
                      color: Colors.white,
                      size: 22,
                    )
                  : SvgPicture.asset(iconAsset, width: 34, height: 34),
            ),
          ),
          Positioned(
            right: 52,
            top: -4.0 - widget.index * 10,
            child: IgnorePointer(
              ignoring: !_isHover || !hasQr,
              child: AnimatedOpacity(
                duration: LauncherTheme.durationFast,
                opacity: _isHover && hasQr ? 1.0 : 0.0,
                child: AnimatedScale(
                  duration: LauncherTheme.durationFast,
                  scale: _isHover && hasQr ? 1.0 : 0.95,
                  alignment: Alignment.centerRight,
                  child: Row(
                    children: [
                      Container(
                        width: 160,
                        height: 160,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            )
                          ],
                        ),
                        child: Image.network(
                          widget.item.qrUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => const Icon(
                            Icons.qr_code,
                            color: Color(0xff8a8a8a),
                            size: 72,
                          ),
                        ),
                      ),
                      const _QrArrow(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String? _getIconAsset(String channel) {
    final lower = channel.toLowerCase();
    if (lower.contains('youtube')) return mediaYoutubeAsset;
    if (lower == 'x' || lower.contains('twitter')) return mediaXAsset;
    if (lower.contains('support') ||
        lower.contains('contact') ||
        lower.contains('客服')) {
      return mediaReportAsset;
    }
    return null;
  }

  IconData _getFallbackIcon(String channel) {
    final lower = channel.toLowerCase();
    if (lower.contains('cafe')) return Icons.local_cafe;
    if (lower.contains('discord') || lower.contains('reddit')) {
      return Icons.forum;
    }
    if (lower.contains('support') || lower.contains('contact')) {
      return Icons.support_agent;
    }
    return Icons.public;
  }
}

class _QrArrow extends StatelessWidget {
  const _QrArrow();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: const Size(12, 18), painter: _QrArrowPainter());
  }
}

class _QrArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
