import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../state/auth_controller.dart';
import '../../../widgets/primary_button.dart';
import '../../calls/call_overlay.dart' show CallOverlayController;
import 'reaction_badge.dart';
import 'scope_post.dart';

/// Where the phone remembers that this person has seen the walkthrough. One
/// key per user, so two people sharing a phone each see it once.
String homeWalkthroughKey(String userId) => 'home_walkthrough_seen_$userId';

/// An invisible widget on Home that, the first time a person lands there, opens
/// a short walkthrough of posts and stories, and never again.
///
/// It is marked as seen the moment it opens, so swiping it away, closing the
/// app or tapping Skip all count: it is shown once, ever. It waits for a free
/// moment (never over a call, a popup or a page the user has opened), which also
/// lets the Refer and earn prompt, which has the same rule, come after it.
class HomeWalkthroughHost extends ConsumerStatefulWidget {
  const HomeWalkthroughHost({
    super.key,
    this.delay = const Duration(milliseconds: 1500),
  });

  /// How long after Home appears before it may open. Short in tests.
  final Duration delay;

  @override
  ConsumerState<HomeWalkthroughHost> createState() =>
      _HomeWalkthroughHostState();
}

class _HomeWalkthroughHostState extends ConsumerState<HomeWalkthroughHost> {
  Timer? _timer;
  bool _busy = false;
  bool _done = false;
  bool? _seen;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, _tryShow);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _retry() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), _tryShow);
  }

  Future<void> _tryShow() async {
    if (_done || _busy || !mounted) return;
    final id = ref.read(authControllerProvider).user?.id;
    if (id == null) return _retry();
    _busy = true;
    try {
      final storage = ref.read(secureStorageProvider);
      final key = homeWalkthroughKey(id);
      if (_seen == null) {
        try {
          _seen = await storage.read(key: key) == '1';
        } catch (_) {
          // Storage unavailable: better to skip it than to show it every time.
          _seen = true;
        }
      }
      if (!mounted) return;
      if (_seen == true) {
        _done = true;
        return;
      }
      // Wait for a free moment: not over a call, a dialog or a pushed page.
      if (CallOverlayController.instance.isActive ||
          ModalRoute.of(context)?.isCurrent != true) {
        return _retry();
      }
      _done = true;
      // Remember it before showing, so it really is only once.
      await storage.write(key: key, value: '1').catchError((_) {});
      if (!mounted) return;
      await showHomeWalkthrough(context);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Opens the walkthrough: four swipeable cards (posts, reactions, comments,
/// stories) with Skip and Next / Got it.
Future<void> showHomeWalkthrough(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _WalkthroughSheet(),
  );
}

class _WalkthroughSheet extends StatefulWidget {
  const _WalkthroughSheet();

  @override
  State<_WalkthroughSheet> createState() => _WalkthroughSheetState();
}

class _WalkthroughSheetState extends State<_WalkthroughSheet> {
  static const _pages = <Widget>[
    _Step(
      art: _PostsArt(),
      title: 'Share what you know',
      body:
          'Tap the pen at the top left of Home to write a post: an Insight, a '
          'Question, a Tip or a Poll. Keep it kind and helpful.',
    ),
    _Step(
      art: _ReactionsArt(),
      title: 'React to posts',
      body:
          'Tap the icon under a post to show you liked it. Hold it to pick '
          'from 8 reactions, like Got in or Honest take.',
    ),
    _Step(
      art: _CommentsArt(),
      title: 'Comment or answer',
      body:
          'Tap the chat bubble to comment, or to answer a question. A '
          "mentor's answer shows first. On a poll, tap an option to vote.",
    ),
    _Step(
      art: _StoriesArt(),
      title: 'Stories last 24 hours',
      body:
          'Tap + on Your story to add a campus moment. Tap a circle to '
          'watch: tap right to skip, left to go back, hold to pause.',
    ),
  ];

  final _controller = PageController();
  int _page = 0;

  bool get _last => _page == _pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  void _next() {
    if (_last) return _close();
    _controller.nextPage(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerRight,
                // Kept (but hidden) on the last card so nothing jumps.
                child: Visibility(
                  visible: !_last,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: TextButton(
                    onPressed: _close,
                    child: const Text(
                      'Skip',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 330,
                child: PageView(
                  controller: _controller,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: _pages,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                label: 'Step ${_page + 1} of ${_pages.length}',
                excludeSemantics: true,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _pages.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _page ? 18 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: i == _page
                              ? AppColors.primary
                              : AppColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              PrimaryButton(label: _last ? 'Got it' : 'Next', onPressed: _next),
            ],
          ),
        ),
      ),
    );
  }
}

/// One card: a small picture, a title and two lines of explanation.
class _Step extends StatelessWidget {
  const _Step({required this.art, required this.title, required this.body});

  final Widget art;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Column(
        children: [
          // At least 150 tall; grows (and the card scrolls) with large text.
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 150),
            child: Center(child: art),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: AppFont.xl,
              fontWeight: AppFont.extraBold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: AppFont.sm,
              height: 1.45,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// The pen and the four kinds of post.
class _PostsArt extends StatelessWidget {
  const _PostsArt();

  @override
  Widget build(BuildContext context) {
    const kinds = [
      (Icons.lightbulb_outline_rounded, 'Insight'),
      (Icons.help_outline_rounded, 'Question'),
      (Icons.tips_and_updates_outlined, 'Tip'),
      (Icons.poll_outlined, 'Poll'),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.primaryLight,
          ),
          child: const Icon(
            Icons.edit_outlined,
            size: 30,
            color: AppColors.primaryDark,
          ),
        ),
        const SizedBox(height: AppSpacing.sm + 4),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (icon, label) in kinds)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15, color: AppColors.primaryDark),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: AppFont.xs,
                        fontWeight: AppFont.bold,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// The eight reactions, drawn with the real reaction icons.
class _ReactionsArt extends StatelessWidget {
  const _ReactionsArt();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 10,
      children: [
        for (final r in kPickerReactions)
          SizedBox(
            width: 74,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ReactionBadge(r, size: 38),
                const SizedBox(height: 4),
                Text(
                  r.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: AppFont.semibold,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A small comment with the "Mentor answer" badge.
class _CommentsArt extends StatelessWidget {
  const _CommentsArt();

  @override
  Widget build(BuildContext context) {
    Widget line(double w) => Container(
      width: w,
      height: 8,
      decoration: BoxDecoration(
        color: AppColors.border,
        borderRadius: BorderRadius.circular(4),
      ),
    );
    // A picture, not content: it keeps its own size whatever the system text
    // size is (the title and the explanation under it still scale).
    return MediaQuery.withNoTextScaling(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          width: 270,
          padding: const EdgeInsets.all(AppSpacing.md - 2),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.card,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primaryLight,
                child: Icon(
                  Icons.person_rounded,
                  size: 18,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            size: 13,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Mentor answer',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: AppFont.bold,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    line(double.infinity),
                    const SizedBox(height: 6),
                    line(150),
                    const SizedBox(height: 12),
                    const Row(
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 16,
                          color: AppColors.textSecondary,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Reply',
                          style: TextStyle(
                            fontSize: AppFont.xs,
                            fontWeight: AppFont.semibold,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Your story" with its plus, next to a story with a new-story ring.
class _StoriesArt extends StatelessWidget {
  const _StoriesArt();

  @override
  Widget build(BuildContext context) {
    Widget avatar(Widget? badge) => Stack(
      clipBehavior: Clip.none,
      children: [
        const CircleAvatar(
          radius: 28,
          backgroundColor: AppColors.primaryLight,
          child: Icon(
            Icons.person_rounded,
            size: 30,
            color: AppColors.primaryDark,
          ),
        ),
        if (badge != null) Positioned(right: -2, bottom: -2, child: badge),
      ],
    );
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        t,
        style: const TextStyle(
          fontSize: AppFont.xs,
          fontWeight: AppFont.bold,
          color: AppColors.textPrimary,
        ),
      ),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(6),
                child: avatar(
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.surface, width: 2),
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              label('Your story'),
            ],
          ),
          const SizedBox(width: AppSpacing.lg),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The ring that marks a story you have not watched yet.
              Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(
                    colors: [
                      AppColors.primary,
                      AppColors.accent,
                      AppColors.primary,
                    ],
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.surface,
                  ),
                  child: avatar(null),
                ),
              ),
              label('New story'),
            ],
          ),
        ],
      ),
    );
  }
}
