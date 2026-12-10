import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'compose_fab.dart' show CreatePostButton;
import 'scope_post_card.dart' show LensPainter;

/// The compact Home header: the pencil that starts a post on the left, the
/// Uniscope wordmark in the middle, and the notification bell (with the
/// mentor's Calls switch before it) on the right. A faint scope lens sits
/// behind it (the Uniscope signature). It keeps the first card and the first
/// post on screen when Home opens. Shared by the aspirant and mentor Home.
class HomeTopBar extends StatelessWidget {
  const HomeTopBar({super.key, this.trailing});

  /// Extra control before the bell (the mentor's Calls switch).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFDDF1EC), Color(0xFFF4F8F7)],
        ),
      ),
      padding: EdgeInsets.fromLTRB(AppSpacing.md, top + 10, AppSpacing.md, 10),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -28,
            top: -top - 20,
            child: IgnorePointer(
              child: CustomPaint(
                size: const Size(190, 190),
                painter: LensPainter(AppColors.primary.withValues(alpha: 0.10)),
              ),
            ),
          ),
          // Both sides share the space left of the wordmark equally, so the
          // wordmark stays in the middle of the screen.
          Row(
            children: [
              const Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: CreatePostButton(),
                ),
              ),
              const UniscopeWordmark(),
              Expanded(
                // The gap keeps the Calls switch off the wordmark; the group
                // shrinks a little rather than touch it.
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (trailing != null) ...[
                            trailing!,
                            const SizedBox(width: 4),
                          ],
                          const SizedBox(
                            width: 40,
                            height: 40,
                            child: Center(
                              child: NotificationBell(
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The Uniscope name, set like the logo: bold and tightly spaced, navy fading
/// into the brand teal, a small graduation cap on the "U" (the logo's cap), and
/// the "o" drawn as the scope's crosshair with an orange centre.
class UniscopeWordmark extends StatelessWidget {
  const UniscopeWordmark({super.key, this.size = 29});

  final double size;

  static const _teal = Color(0xFF2F8F88);

  Widget _word(String text, List<Color> colors) {
    final style = TextStyle(
      fontSize: size,
      height: 1,
      fontWeight: FontWeight.w800,
      letterSpacing: -size * 0.035,
      color: Colors.white, // replaced by the gradient
    );
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) =>
          LinearGradient(colors: colors).createShader(rect),
      child: Text(text, style: style, maxLines: 1, softWrap: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = size * 0.56;
    return Semantics(
      label: 'Uniscope',
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            // The lowercase letters sit about the middle of the line, so the
            // crosshair is centred on them.
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _word('Unisc', const [
                AppColors.logoNavy,
                AppColors.logoNavy,
                _teal,
              ]),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  size * 0.025,
                  size * 0.08,
                  size * 0.025,
                  0,
                ),
                child: CustomPaint(
                  size: Size.square(o),
                  painter: const _CrosshairPainter(_teal, AppColors.accent),
                ),
              ),
              _word('pe', const [_teal, AppColors.primary]),
            ],
          ),
          // The logo's graduation cap, on top of the U.
          Positioned(
            left: size * 0.03,
            top: -size * 0.2,
            child: CustomPaint(
              size: Size(size * 0.66, size * 0.4),
              painter: const _CapPainter(AppColors.logoNavy, AppColors.accent),
            ),
          ),
        ],
      ),
    );
  }
}

/// The scope-sight "o": a ring with four short ticks and a centre dot.
class _CrosshairPainter extends CustomPainter {
  const _CrosshairPainter(this.ring, this.dot);
  final Color ring;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final paint = Paint()
      ..color = ring
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.15
      ..strokeCap = StrokeCap.round;
    final ringR = r * 0.74;
    canvas.drawCircle(c, ringR, paint);
    for (final d in const [
      Offset(1, 0),
      Offset(-1, 0),
      Offset(0, 1),
      Offset(0, -1),
    ]) {
      canvas.drawLine(c + d * (ringR - r * 0.22), c + d * r, paint);
    }
    canvas.drawCircle(c, r * 0.22, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_CrosshairPainter old) =>
      old.ring != ring || old.dot != dot;
}

/// A small mortarboard: a flat diamond top, a band under it and a tassel.
class _CapPainter extends CustomPainter {
  const _CapPainter(this.color, this.tassel);
  final Color color;
  final Color tassel;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fill = Paint()..color = color;
    // The band under the board.
    final band = Path()
      ..moveTo(w * 0.22, h * 0.5)
      ..lineTo(w * 0.22, h * 0.78)
      ..quadraticBezierTo(w * 0.5, h * 1.0, w * 0.78, h * 0.78)
      ..lineTo(w * 0.78, h * 0.5)
      ..close();
    canvas.drawPath(band, fill);
    // The board.
    final board = Path()
      ..moveTo(0, h * 0.34)
      ..lineTo(w * 0.5, 0)
      ..lineTo(w, h * 0.34)
      ..lineTo(w * 0.5, h * 0.68)
      ..close();
    canvas.drawPath(board, fill);
    // The tassel.
    final cord = Paint()
      ..color = tassel
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.06
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.9, h * 0.38), Offset(w * 0.9, h * 0.9), cord);
    canvas.drawCircle(
      Offset(w * 0.9, h * 0.94),
      w * 0.06,
      Paint()..color = tassel,
    );
  }

  @override
  bool shouldRepaint(_CapPainter old) =>
      old.color != color || old.tassel != tassel;
}
