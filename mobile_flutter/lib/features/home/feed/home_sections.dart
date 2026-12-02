import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'home_feed.dart' show kFeedPurple;

const _ink = Color(0xFF1E1B3A);
const _muted = Color(0xFF6B6890);

const _cardShadow = [
  BoxShadow(color: Color(0x1A503CAA), blurRadius: 22, offset: Offset(0, 8)),
];

// ───────────────────────────── Hero ────────────────────────────────

/// The Home header: a pastel campus scene with the greeting, a headline and
/// (optionally) a search bar. Shared by the aspirant and mentor Home.
class HomeHero extends StatelessWidget {
  const HomeHero({
    super.key,
    required this.greeting,
    required this.firstName,
    required this.displayName,
    required this.avatarUrl,
    required this.headline,
    this.trailing,
    this.onSearch,
    this.searchHint = 'Search colleges, courses, mentors',
  });

  final String greeting;
  final String? firstName;
  final String? displayName;
  final String? avatarUrl;
  final String headline;

  /// Extra control in the top row (the mentor's Calls switch).
  final Widget? trailing;

  /// Shows a search bar when set.
  final VoidCallback? onSearch;
  final String searchHint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final top = MediaQuery.of(context).padding.top;
        final scene = c.maxWidth * 350 / 390;
        final height = (scene < 330 ? 330.0 : scene) + top;
        return Container(
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFF6F1FF), Color(0xFFE7DDFF)],
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: scene,
                child: const CustomPaint(painter: _CampusPainter()),
              ),
              Positioned(
                left: AppSpacing.md,
                right: AppSpacing.md,
                top: top + 14,
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: _cardShadow,
                      ),
                      child: Image.asset(
                        'assets/logo/uniscope_icon.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Uniscope',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: AppFont.xl,
                          fontWeight: AppFont.extraBold,
                          color: Color(0xFF2B2750),
                        ),
                      ),
                    ),
                    if (trailing != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                          boxShadow: _cardShadow,
                        ),
                        child: trailing,
                      ),
                      const SizedBox(width: 8),
                    ],
                    const NotificationBell(color: Color(0xFF4A3F9A)),
                    if (displayName != null) ...[
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () => context.go('/profile'),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            boxShadow: _cardShadow,
                          ),
                          child: AppAvatar(
                            name: displayName!,
                            size: 36,
                            solid: true,
                            avatarUrl: avatarUrl,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                left: AppSpacing.md,
                right: AppSpacing.md,
                top: top + 74,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      firstName == null ? greeting : '$greeting, $firstName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: AppFont.sm,
                        fontWeight: AppFont.bold,
                        color: kFeedPurple,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      headline,
                      style: const TextStyle(
                        fontSize: 27,
                        height: 1.1,
                        fontWeight: AppFont.extraBold,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ),
              if (onSearch != null)
                Positioned(
                  left: AppSpacing.md,
                  right: AppSpacing.md,
                  bottom: 18,
                  child: GestureDetector(
                    onTap: onSearch,
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: _cardShadow,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search_rounded, color: kFeedPurple),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              searchHint,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: _muted, fontSize: 13.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CampusPainter extends CustomPainter {
  const _CampusPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn in a 390 x 350 design space, scaled to fit the width.
    canvas.save();
    canvas.scale(size.width / 390);
    Paint fill(Color c) => Paint()..color = c;

    // Sun
    canvas.drawCircle(const Offset(318, 118), 44, fill(const Color(0x59FFE9B8)));
    canvas.drawCircle(const Offset(318, 118), 30, fill(const Color(0xFFFFE9B8)));

    // Hills
    canvas.drawOval(Rect.fromCenter(center: const Offset(90, 372), width: 420, height: 148), fill(const Color(0xFFD6C9FA)));
    canvas.drawOval(Rect.fromCenter(center: const Offset(330, 378), width: 440, height: 160), fill(const Color(0xFFC9BAF6)));
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(195, 384), width: 480, height: 140),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFCFEFE2), Color(0xFFB7E2D3)],
        ).createShader(Rect.fromCenter(center: const Offset(195, 384), width: 480, height: 140)),
    );

    // Trees
    void tree(double x, double y, double r, Color leaf) {
      canvas.drawRect(Rect.fromLTWH(x - 2.5, y, 5, r * 1.2), fill(const Color(0xFF9C7A66)));
      canvas.drawCircle(Offset(x, y - 6), r, fill(leaf));
      canvas.drawCircle(Offset(x - 8, y - 14), r * 0.36, fill(const Color(0x59FFFFFF)));
    }

    tree(66, 266, 22, const Color(0xFFB9A4F8));
    tree(100, 282, 15, const Color(0xFF9DDCC0));
    tree(320, 266, 22, const Color(0xFF9DDCC0));
    tree(290, 282, 15, const Color(0xFFB9A4F8));

    // Hall
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(110, 288, 170, 8), const Radius.circular(2)), fill(const Color(0xFFF1ECFF)));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(118, 280, 154, 8), const Radius.circular(2)), fill(const Color(0xFFE3DBFB)));
    const body = Rect.fromLTWH(122, 226, 146, 54);
    canvas.drawRect(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFE9E2FF)],
        ).createShader(body),
    );
    for (final x in [130.0, 150.0, 170.0, 211.0, 231.0, 251.0]) {
      canvas.drawRect(Rect.fromLTWH(x, 232, 9, 48), fill(Colors.white));
    }
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(188, 248, 14, 32), const Radius.circular(5)), fill(const Color(0xFFFFD9A0)));
    canvas.drawPath(
      Path()
        ..moveTo(114, 226)
        ..lineTo(195, 190)
        ..lineTo(276, 226)
        ..close(),
      fill(const Color(0xFFF6F2FF)),
    );
    const dome = Rect.fromLTWH(160, 157, 70, 70);
    canvas.drawArc(
      dome,
      3.14159,
      3.14159,
      true,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFC7B6FF), Color(0xFF9C82F2)],
        ).createShader(dome),
    );
    canvas.drawLine(const Offset(195, 157), const Offset(195, 139), Paint()..color = const Color(0xFF8A74E6)..strokeWidth = 1.8);
    canvas.drawPath(
      Path()
        ..moveTo(195, 139)
        ..lineTo(210, 144)
        ..lineTo(195, 149)
        ..close(),
      fill(const Color(0xFFFF9EB8)),
    );
    final tp = TextPainter(
      text: const TextSpan(
        text: 'UNISCOPE',
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: kFeedPurple),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(195 - tp.width / 2, 209));

    // Clouds
    void cloud(double x, double y, double s, double a) {
      final p = fill(Colors.white.withValues(alpha: a));
      canvas.drawCircle(Offset(x + 12 * s, y + 16 * s), 10 * s, p);
      canvas.drawCircle(Offset(x + 28 * s, y + 9 * s), 12 * s, p);
      canvas.drawCircle(Offset(x + 46 * s, y + 14 * s), 11 * s, p);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + 6 * s, y + 14 * s, 50 * s, 12 * s), Radius.circular(6 * s)), p);
    }

    cloud(250, 170, 1.0, 0.85);
    cloud(26, 150, 0.8, 0.7);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CampusPainter old) => false;
}

// ─────────────────────────── Shortcuts ─────────────────────────────

class ShortcutItem {
  const ShortcutItem(this.label, this.icon, this.bg, this.fg, this.onTap);
  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;
}

class HomeShortcuts extends StatelessWidget {
  const HomeShortcuts({super.key, required this.items});
  final List<ShortcutItem> items;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final s in items)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: s.onTap,
              child: Column(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: s.bg,
                      borderRadius: BorderRadius.circular(19),
                      boxShadow: _cardShadow,
                    ),
                    child: Icon(s.icon, color: s.fg, size: 26),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF2B2750),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
