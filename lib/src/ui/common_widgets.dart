import 'package:flutter/material.dart';

import 'launcher_theme.dart';

class YellowButton extends StatefulWidget {
  const YellowButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.textStyle,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final TextStyle? textStyle;

  @override
  State<YellowButton> createState() => _YellowButtonState();
}

class _YellowButtonState extends State<YellowButton> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null;
    final color = disabled
        ? const Color(0xffe1e1e1)
        : _down
            ? LauncherTheme.secondaryActive
            : _hover
                ? LauncherTheme.secondaryHover
                : LauncherTheme.secondary;

    return MouseRegion(
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _down = false;
      }),
      child: GestureDetector(
        onTapDown: disabled ? null : (_) => setState(() => _down = true),
        onTapUp: disabled ? null : (_) => setState(() => _down = false),
        onTapCancel: disabled ? null : () => setState(() => _down = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: LauncherTheme.durationFast,
          curve: Curves.easeOut,
          height: 40,
          constraints: const BoxConstraints(minWidth: 88),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          transform: Matrix4.translationValues(0, _hover && !disabled ? -1.5 : 0, 0),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
            boxShadow: _hover && !disabled
                ? [
                    BoxShadow(
                      color: LauncherTheme.secondary.withValues(alpha: 0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    )
                  ]
                : [],
          ),
          child: DefaultTextStyle(
            style: (widget.textStyle ?? const TextStyle(fontSize: 14)).copyWith(
              color: disabled ? const Color(0xff9f9f9f) : Colors.black,
              fontWeight: FontWeight.w400,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.onPressed, required this.child});

  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        enabledMouseCursor: SystemMouseCursors.click,
        minimumSize: const Size(88, 40),
        foregroundColor: Colors.black,
        side: const BorderSide(color: Colors.black),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      child: child,
    );
  }
}

class LinkText extends StatefulWidget {
  const LinkText({
    super.key,
    required this.text,
    required this.onTap,
    this.color = LauncherTheme.textSecondary,
  });

  final String text;
  final VoidCallback onTap;
  final Color color;

  @override
  State<LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<LinkText> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedDefaultTextStyle(
          duration: LauncherTheme.durationFast,
          style: TextStyle(
            color: _hover ? const Color(0xff3f3f3f) : widget.color,
            fontSize: 14,
            decoration: TextDecoration.underline,
          ),
          child: Text(widget.text),
        ),
      ),
    );
  }
}

class HeaderButton extends StatefulWidget {
  const HeaderButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.isClose = false,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final bool isClose;

  @override
  State<HeaderButton> createState() => _HeaderButtonState();
}

class _HeaderButtonState extends State<HeaderButton> {
  bool _isHover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHover = true),
      onExit: (_) => setState(() => _isHover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: LauncherTheme.durationFast,
          width: 24,
          height: 24,
          transformAlignment: Alignment.center,
          transform: Matrix4.diagonal3Values(
            _isHover ? 1.1 : 1.0,
            _isHover ? 1.1 : 1.0,
            1.0,
          ),
          decoration: BoxDecoration(
            color: _isHover
                ? (widget.isClose
                    ? LauncherTheme.error
                    : const Color(0x75000000))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(widget.icon, color: Colors.white, size: 16),
        ),
      ),
    );
  }
}

class ActionIcon extends StatefulWidget {
  const ActionIcon({super.key, required this.onTap, required this.icon});

  final VoidCallback onTap;
  final IconData icon;

  @override
  State<ActionIcon> createState() => _ActionIconState();
}

class _ActionIconState extends State<ActionIcon> {
  bool _isHover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHover = true),
      onExit: (_) => setState(() => _isHover = false),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: LauncherTheme.durationFast,
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _isHover ? const Color(0xffdfe1e7) : const Color(0xffebedf1),
          ),
          child: Icon(widget.icon, color: const Color(0xffa5a8b3), size: 18),
        ),
      ),
    );
  }
}

class ImageButton extends StatelessWidget {
  const ImageButton({
    super.key,
    required this.asset,
    required this.onTap,
    required this.onHover,
  });

  final String asset;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        onTap: onTap,
        child: Image.asset(asset, width: 264, height: 72, fit: BoxFit.contain),
      ),
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.progress, this.striped = false});

  final double progress;
  final bool striped;

  @override
  Widget build(BuildContext context) {
    final value = (progress / 100).clamp(0.0, 1.0);
    return Container(
      width: double.infinity,
      height: striped ? 16 : 12,
      decoration: BoxDecoration(
        color: const Color(0xfff7f8fa),
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1a000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          )
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: value,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [LauncherTheme.secondaryHover, LauncherTheme.secondary],
            ),
            borderRadius: BorderRadius.circular(5),
          ),
          child: striped ? const ProgressStripe() : const SizedBox.expand(),
        ),
      ),
    );
  }
}

class ProgressStripe extends StatefulWidget {
  const ProgressStripe({super.key});

  @override
  State<ProgressStripe> createState() => _ProgressStripeState();
}

class _ProgressStripeState extends State<ProgressStripe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return CustomPaint(
          painter: _StripePainter(offset: _controller.value * 32),
        );
      },
    );
  }
}

class _StripePainter extends CustomPainter {
  const _StripePainter({required this.offset});

  final double offset;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x33ffffff); // Smoother, lighter stripe
    for (var x = -32.0 - offset; x < size.width + 32; x += 32) {
      final path = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + 16, 0)
        ..lineTo(x + 32, 0)
        ..lineTo(x + 16, size.height)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StripePainter oldDelegate) =>
      oldDelegate.offset != offset;
}
