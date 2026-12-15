import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'scope_post.dart';
import 'scope_post_card.dart' show LensPainter, MiniLens;

/// What the big card at the top of Home is about, depending on who is looking
/// and what is going on.
enum HeroKind {
  /// A mentor answered a question lately (shown to aspirants).
  answer,

  /// Questions are waiting for a mentor's answer (shown to mentors).
  waiting,

  /// The question of the day (everyone else, and when nothing else applies).
  question,
}

HeroKind heroKindOf(HomeHighlights h) {
  if ((h.waiting?.count ?? 0) > 0) return HeroKind.waiting;
  if (h.answerForYou != null) return HeroKind.answer;
  return HeroKind.question;
}

const _heroHeight = 226.0;

/// "For you today": a small deck of highlight cards. The top card is solid teal
/// with white text, two lighter cards peek out underneath, and a drag (or the
/// counter) sends the top card to the back so the next one comes forward. Every
/// card has the same height so the feed below never jumps. It holds what is
/// waiting for a mentor, a mentor's answer, and the question of the day.
class HomeHeroCard extends StatefulWidget {
  const HomeHeroCard({
    super.key,
    required this.highlights,
    required this.onReadAnswer,
    required this.onAskMentor,
    required this.onAnswerWaiting,
    required this.onAnswerQuestion,
  });

  final HomeHighlights highlights;

  /// Open a post (with its comments), by post id.
  final void Function(String postId) onReadAnswer;
  final VoidCallback onAskMentor;
  final void Function(String postId) onAnswerWaiting;
  final VoidCallback onAnswerQuestion;

  @override
  State<HomeHeroCard> createState() => _HomeHeroCardState();
}

class _HomeHeroCardState extends State<HomeHeroCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  int _index = 0;
  double _dx = 0;
  double _from = 0;
  double _to = 0;
  bool _advance = false;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      setState(
        () =>
            _dx = _from + (_to - _from) * Curves.easeOut.transform(_anim.value),
      );
    });
    _anim.addStatusListener((s) {
      if (s != AnimationStatus.completed) return;
      setState(() {
        if (_advance) _index++;
        _dx = 0;
        _advance = false;
      });
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  List<Widget> _slides() {
    final h = widget.highlights;
    return [
      if ((h.waiting?.count ?? 0) > 0)
        _WaitingHero(
          waiting: h.waiting!,
          onAnswer: () => widget.onAnswerWaiting(h.waiting!.sample.first.id),
        ),
      if (h.answerForYou != null)
        _AnswerHero(
          answer: h.answerForYou!,
          onRead: () => widget.onReadAnswer(h.answerForYou!.postId),
        ),
      _QuestionHero(text: h.question, onAnswer: widget.onAnswerQuestion),
    ];
  }

  void _settle({required double width, required double velocity}) {
    final fling = _dx.abs() > width * 0.25 || velocity.abs() > 700;
    _from = _dx;
    _advance = fling;
    _to = fling ? (_dx == 0 ? velocity : _dx).sign * width * 1.2 : 0;
    _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final slides = _slides();
    final n = slides.length;
    // A larger text-size setting makes the cards taller; leave room for it.
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    final height = _heroHeight * (1 + (scale - 1) * 0.8);
    if (n == 1) {
      return SizedBox(
        height: height,
        child: _DeckCard(child: slides.first),
      );
    }
    final current = _index % n;
    final behind = n > 2 ? 2 : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const MiniLens(color: AppColors.primaryDark, size: 18),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'For you today',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFD6E9E5),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '${current + 1} of $n',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, c) {
            final width = c.maxWidth;
            return SizedBox(
              height: height + behind * 9.0,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var k = behind; k >= 1; k--)
                    Positioned(
                      left: 9.0 * k,
                      right: 9.0 * k,
                      top: 9.0 * k,
                      height: height,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          color: k == 1
                              ? const Color(0xFF7DBBB4)
                              : const Color(0xFFAAD2CC),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: height,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragStart: (_) => _anim.stop(),
                      onHorizontalDragUpdate: (d) =>
                          setState(() => _dx += d.delta.dx),
                      onHorizontalDragEnd: (d) => _settle(
                        width: width,
                        velocity: d.primaryVelocity ?? 0,
                      ),
                      child: Transform.translate(
                        offset: Offset(_dx, 0),
                        child: Transform.rotate(
                          angle: (_dx / width) * 0.12,
                          child: _DeckCard(child: slides[current]),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _DeckCard extends StatelessWidget {
  const _DeckCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3C8F88), Color(0xFF1F5A54)],
        ),
      ),
      child: CustomPaint(
        painter: LensPainter(Colors.white.withValues(alpha: 0.10)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: child,
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.icon);
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// The card's one action: a white pill.
class _ActionPill extends StatelessWidget {
  const _ActionPill(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 16,
                color: AppColors.primaryDark,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuestionHero extends StatelessWidget {
  const _QuestionHero({required this.text, required this.onAnswer});
  final String text;
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Chip('Question of the day', Icons.help_outline_rounded),
        const SizedBox(height: 12),
        Text(
          text,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 19,
            height: 1.28,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        const Spacer(),
        _ActionPill('Answer', onAnswer),
      ],
    );
  }
}

class _AnswerHero extends StatelessWidget {
  const _AnswerHero({required this.answer, required this.onRead});
  final AnswerForYou answer;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final m = answer.mentor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Chip('A mentor answered', Icons.verified_rounded),
        const SizedBox(height: 10),
        Text(
          answer.question,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 17,
            height: 1.28,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          answer.answer,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.4,
            color: Colors.white.withValues(alpha: 0.82),
          ),
        ),
        const Spacer(),
        Row(
          children: [
            AppAvatar(
              name: m.displayName,
              size: 28,
              solid: true,
              avatarUrl: m.avatarUrl,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                m.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            _ActionPill('Read', onRead),
          ],
        ),
      ],
    );
  }
}

class _WaitingHero extends StatelessWidget {
  const _WaitingHero({required this.waiting, required this.onAnswer});
  final WaitingQuestions waiting;
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context) {
    final n = waiting.count;
    final first = waiting.sample.first.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Chip('Waiting for a mentor', Icons.hourglass_empty_rounded),
        const SizedBox(height: 12),
        Text(
          n == 1 ? '1 question needs an answer' : '$n questions need an answer',
          style: const TextStyle(
            fontSize: 20,
            height: 1.2,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          first,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.4,
            color: Colors.white.withValues(alpha: 0.82),
          ),
        ),
        const Spacer(),
        _ActionPill('Answer it', onAnswer),
      ],
    );
  }
}

/// A placeholder in the hero's shape while Home highlights load.
class HomeHeroSkeleton extends StatelessWidget {
  const HomeHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: _heroHeight,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        color: const Color(0xFFE3EFEC),
      ),
      child: const Center(child: MiniLens(color: Color(0xFFB7D4CE), size: 34)),
    );
  }
}

// ───────────────────── Cards spaced down the feed ─────────────────────

class _SoftCard extends StatelessWidget {
  const _SoftCard({required this.color, required this.child, this.onTap});
  final Color color;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

/// The question of the day, as a quiet card between posts (when the big card
/// at the top is about something else).
class QuestionCard extends StatelessWidget {
  const QuestionCard({super.key, required this.text, required this.onAnswer});
  final String text;
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context) {
    return _SoftCard(
      color: const Color(0xFFE1F5EE),
      onTap: onAnswer,
      child: Row(
        children: [
          const MiniLens(color: Color(0xFF0F6E56), size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Question of the day',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F6E56),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF04342C),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.arrow_forward_rounded, color: Color(0xFF0F6E56)),
        ],
      ),
    );
  }
}

/// A mentor who has been answering lately, with a way to their profile or a chat.
class MentorToMeetCard extends StatelessWidget {
  const MentorToMeetCard({
    super.key,
    required this.meet,
    required this.onProfile,
    required this.onChat,
  });

  final MentorToMeet meet;
  final VoidCallback onProfile;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final m = meet.mentor;
    return _SoftCard(
      color: const Color(0xFFEEEDFE),
      onTap: onProfile,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Mentor to meet',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF534AB7),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              AppAvatar(
                name: m.displayName,
                size: 46,
                solid: true,
                avatarUrl: m.avatarUrl,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            m.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF26215C),
                            ),
                          ),
                        ),
                        if (m.isVerified) ...[
                          const SizedBox(width: 3),
                          const Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: Color(0xFF534AB7),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      [
                        if (m.detail.isNotEmpty) m.detail,
                        meet.answers == 1
                            ? 'answered 1 question lately'
                            : 'answered ${meet.answers} questions lately',
                      ].join('  ·  '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF534AB7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              FilledButton(
                onPressed: onProfile,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF534AB7),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                child: const Text(
                  'View profile',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onChat,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF534AB7),
                  side: const BorderSide(color: Color(0xFF534AB7)),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                child: const Text(
                  'Chat',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
