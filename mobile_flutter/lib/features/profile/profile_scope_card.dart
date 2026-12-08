import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../widgets/app_widgets.dart';
import '../home/feed/scope_post_card.dart' show LensPainter;

const _heroTop = Color(0xFF3C8F88);
const _heroBottom = Color(0xFF1F5A54);

/// The top of the Profile page: a deep teal cover with the lens watermark, a
/// big ringed avatar, the name, chips and the member ID (tap to copy).
class ProfileHero extends StatelessWidget {
  const ProfileHero({
    super.key,
    required this.name,
    required this.avatarUrl,
    required this.chips,
    required this.uniqueId,
    required this.onEditAvatar,
    this.subtitle,
  });

  final String name;
  final String? avatarUrl;
  final List<Widget> chips;
  final String? uniqueId;
  final String? subtitle;
  final VoidCallback onEditAvatar;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_heroTop, _heroBottom],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -34,
              top: -34,
              child: SizedBox(
                width: 190,
                height: 190,
                child: CustomPaint(
                  painter: LensPainter(Colors.white.withValues(alpha: 0.10)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                          child: AppAvatar(
                            name: name,
                            size: 84,
                            avatarUrl: avatarUrl,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Material(
                            color: Colors.white,
                            shape: const CircleBorder(),
                            elevation: 2,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: onEditAvatar,
                              child: const Padding(
                                padding: EdgeInsets.all(7),
                                child: Icon(
                                  Icons.edit_rounded,
                                  size: 15,
                                  color: _heroBottom,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    if ((subtitle ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: chips,
                    ),
                    if (uniqueId != null) ...[
                      const SizedBox(height: 14),
                      GestureDetector(
                        onTap: () async {
                          await Clipboard.setData(
                            ClipboardData(text: uniqueId!),
                          );
                          if (context.mounted) {
                            showAppSnackBar(
                              context,
                              'ID copied. It is also your invite code.',
                            );
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'ID  $uniqueId',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                  letterSpacing: 0.4,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.copy_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One step on the "Your Scope" journey.
class ScopeStep {
  const ScopeStep({
    required this.label,
    required this.hint,
    required this.done,
    this.onTap,
  });
  final String label;
  final String hint;
  final bool done;
  final VoidCallback? onTap;
}

/// "Your Scope": a lens-style progress ring and the next few things that make
/// a profile stand out. Each undone step opens the screen that completes it.
class ProfileScopeCard extends StatelessWidget {
  const ProfileScopeCard({
    super.key,
    required this.steps,
    required this.mentor,
  });
  final List<ScopeStep> steps;
  final bool mentor;

  @override
  Widget build(BuildContext context) {
    final done = steps.where((s) => s.done).length;
    final complete = done == steps.length;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 58,
                height: 58,
                child: CustomPaint(
                  painter: _RingPainter(done / steps.length),
                  child: Center(
                    child: Text(
                      '$done/${steps.length}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Your Scope',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      complete
                          ? (mentor
                                ? 'Fully set up. Aspirants can find and book you.'
                                : 'You have done it all. Keep exploring.')
                          : (mentor
                                ? 'Finish these so more aspirants can find and book you.'
                                : 'A few steps to get the most from Uniscope.'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!complete) ...[
            const SizedBox(height: 12),
            for (final s in steps) _StepRow(step: s),
          ],
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});
  final ScopeStep step;

  @override
  Widget build(BuildContext context) {
    final tappable = !step.done && step.onTap != null;
    return InkWell(
      onTap: tappable ? step.onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: step.done ? AppColors.primary : Colors.transparent,
                border: Border.all(
                  color: step.done ? AppColors.primary : AppColors.border,
                  width: 1.6,
                ),
              ),
              child: step.done
                  ? const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: Colors.white,
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: step.done
                          ? AppColors.textMuted
                          : AppColors.textPrimary,
                      decoration: step.done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (!step.done)
                    Text(
                      step.hint,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            if (tappable)
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
              ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = rect.deflate(4);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = AppColors.primaryLight;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 3 * math.pi / 2,
        colors: [_heroTop, _heroBottom],
      ).createShader(rect);
    canvas.drawArc(inset, 0, math.pi * 2, false, track);
    if (progress > 0) {
      canvas.drawArc(inset, -math.pi / 2, math.pi * 2 * progress, false, arc);
    }
    // The lens handle, so the ring reads as a magnifier.
    final handle = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = _heroBottom;
    final c = inset.center;
    final r = inset.width / 2;
    final a = math.pi / 4;
    canvas.drawLine(
      c + Offset(math.cos(a), math.sin(a)) * (r + 1),
      c + Offset(math.cos(a), math.sin(a)) * (r + 5),
      handle,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

/// A small translucent chip for the cover, with an optional coloured dot.
class HeroChip extends StatelessWidget {
  const HeroChip({super.key, required this.label, this.dot});
  final String label;
  final Color? dot;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dot != null) ...[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
        ],
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ],
    ),
  );
}
