import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/sessions_api.dart';
import '../../../core/network/universities_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import '../../calls/call_overlay.dart' show CallOverlayController;
import '../../sessions/call_time_windows.dart';
import 'home_feed.dart' show kFeedPurple;

const _ink = Color(0xFF1E1B3A);
const _muted = Color(0xFF6B6890);
const _line = Color(0xFFF0ECFF);
const _lilac = Color(0xFFEDE7FF);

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

// ───────────────────────────── Stats ───────────────────────────────

class StatItem {
  const StatItem(this.icon, this.bg, this.fg, this.value, this.label);
  final IconData icon;
  final Color bg;
  final Color fg;
  final String value;
  final String label;
}

class HomeStats extends StatelessWidget {
  const HomeStats({super.key, required this.title, required this.stats});
  final String title;
  final List<StatItem> stats;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(title),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            for (var i = 0; i < stats.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: _cardShadow,
                    border: Border.all(color: _line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: stats[i].bg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(stats[i].icon, size: 16, color: stats[i].fg),
                      ),
                      const SizedBox(height: 10),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          stats[i].value,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ),
                      Text(
                        stats[i].label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: _muted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
        ),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            child: Text(
              action!,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: kFeedPurple,
              ),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────── Upcoming session ──────────────────────────

/// The next call this account has coming up. Shows the real next accepted
/// call (scheduled, or live); an empty state when there isn't one.
class UpcomingSessionCard extends StatelessWidget {
  const UpcomingSessionCard({
    super.key,
    required this.sessions,
    required this.isMentor,
  });

  final List<Session> sessions;
  final bool isMentor;

  Session? get _next {
    final calls = sessions.where((s) {
      if (s.type != 'AUDIO_CALL') return false;
      return s.status == SessionStatus.accepted ||
          s.status == SessionStatus.ringing ||
          s.status == SessionStatus.inProgress;
    }).toList();
    if (calls.isEmpty) return null;
    // Live ones first, then the soonest scheduled one, instant ones last.
    calls.sort((a, b) {
      if (a.status == SessionStatus.inProgress &&
          b.status != SessionStatus.inProgress) {
        return -1;
      }
      if (b.status == SessionStatus.inProgress &&
          a.status != SessionStatus.inProgress) {
        return 1;
      }
      final ta = a.confirmedFor ?? DateTime.fromMillisecondsSinceEpoch(1 << 50);
      final tb = b.confirmedFor ?? DateTime.fromMillisecondsSinceEpoch(1 << 50);
      return ta.compareTo(tb);
    });
    return calls.first;
  }

  @override
  Widget build(BuildContext context) {
    final s = _next;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          'Upcoming session',
          action: 'All sessions',
          onAction: () => context.go('/chats'),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: _cardShadow,
            border: Border.all(color: _line),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Colors.white, Color(0xFFF4EEFF)],
            ),
          ),
          child: s == null ? _empty(context) : _filled(context, s),
        ),
      ],
    );
  }

  Widget _empty(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: _lilac,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(Icons.event_available_rounded, color: kFeedPurple),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'No upcoming session',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _ink),
              ),
              const SizedBox(height: 2),
              Text(
                isMentor
                    ? 'Booked calls will show up here.'
                    : 'Book a call with a mentor to get started.',
                style: const TextStyle(fontSize: 12.5, color: _muted),
              ),
            ],
          ),
        ),
        if (!isMentor)
          FilledButton(
            onPressed: () => context.go('/mentors'),
            style: FilledButton.styleFrom(
              backgroundColor: kFeedPurple,
              shape: const StadiumBorder(),
            ),
            child: const Text('Find mentors'),
          ),
      ],
    );
  }

  Widget _filled(BuildContext context, Session s) {
    final name = isMentor ? s.aspirantName : s.mentorName;
    final avatar = isMentor ? s.aspirantAvatarUrl : s.mentorAvatarUrl;
    final live = s.status == SessionStatus.inProgress;
    final when = s.confirmedFor;
    final joinable = isScheduledCallJoinableNow(when, alreadyLive: live);
    final subtitle = live
        ? 'In progress'
        : when == null
            ? 'Instant call'
            : friendlyCallTime(when);
    return Row(
      children: [
        AppAvatar(name: name, size: 50, solid: true, avatarUrl: avatar),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Call with $name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _ink),
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(fontSize: 12.5, color: _muted)),
            ],
          ),
        ),
        FilledButton(
          onPressed: joinable
              ? () => CallOverlayController.instance.open(s.id)
              : () => context.go('/chats'),
          style: FilledButton.styleFrom(
            backgroundColor: joinable ? kFeedPurple : _lilac,
            foregroundColor: joinable ? Colors.white : kFeedPurple,
            shape: const StadiumBorder(),
          ),
          child: Text(joinable ? 'Join call' : 'View'),
        ),
      ],
    );
  }
}

// ──────────────────── Recommended colleges ─────────────────────────

class RecommendedColleges extends StatelessWidget {
  const RecommendedColleges({super.key, required this.colleges});
  final List<University> colleges;

  static const _tints = [
    [Color(0xFFE4DAFF), Color(0xFFC7B6FF), Color(0xFF6B47DC)],
    [Color(0xFFD8F3E7), Color(0xFFA8E0C9), Color(0xFF1F8F66)],
    [Color(0xFFFFE5D6), Color(0xFFFFC7A8), Color(0xFFC2501B)],
    [Color(0xFFDCEBFF), Color(0xFFB3D2FF), Color(0xFF2F6FD6)],
  ];

  @override
  Widget build(BuildContext context) {
    if (colleges.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          'Recommended colleges',
          action: 'See all',
          onAction: () => context.go('/colleges'),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 206,
          child: ListView.separated(
            clipBehavior: Clip.none,
            scrollDirection: Axis.horizontal,
            itemCount: colleges.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (_, i) {
              final u = colleges[i];
              final t = _tints[i % _tints.length];
              return GestureDetector(
                onTap: () => context.push(
                  '/colleges/detail',
                  extra: {'universitySlug': u.slug, 'universityName': u.name},
                ),
                child: Container(
                  width: 204,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: _cardShadow,
                    border: Border.all(color: _line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 84,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [t[0], t[1]],
                          ),
                        ),
                        child: Stack(
                          children: [
                            const Center(
                              child: Icon(Icons.account_balance_rounded, size: 40, color: Colors.white),
                            ),
                            if (u.stream != null)
                              Positioned(
                                left: 12,
                                top: 12,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    u.stream!,
                                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: t[2]),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              u.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                height: 1.25,
                                fontWeight: FontWeight.w800,
                                color: _ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              u.locationLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: _muted),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                if (u.rating != null) ...[
                                  const Icon(Icons.star_rounded, size: 16, color: Color(0xFFF5B83D)),
                                  const SizedBox(width: 3),
                                  Text(
                                    '${u.rating!.toStringAsFixed(1)} (${u.reviewCount})',
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: _ink),
                                  ),
                                ],
                                const Spacer(),
                                const Text(
                                  'View',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kFeedPurple),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
