import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/community_api.dart'
    show CommunityException, communityApiProvider;
import '../../../core/network/mentors_api.dart';
import '../../../core/network/sessions_api.dart' show kCallSlotMinutes;
import '../../../core/network/users_api.dart' show myProfileProvider;
import '../../../core/network/wallet_api.dart'
    show slotUniminutes, uniminutesLabel;
import '../../../core/theme/app_theme.dart';
import '../../../state/auth_controller.dart';
import '../../../widgets/app_widgets.dart';
import '../../sessions/call_request_sheet.dart' show showCallRequestSheet;
import '../../mentors/mentor_list_screen.dart'
    show kNoMentorFilters, mentorsListProvider;
import '../../profile/profile_options.dart' show kStreamOptions;
import 'compose_fab.dart' show composeFromHome;
import 'rich_text.dart';
import 'scope_post.dart';
import 'story_composer.dart' show StoryMomentCard;
import 'story_moment.dart';

/// The mentors on the aspirant's Home: call-available mentors first (same rule
/// as the Mentors tab), then by rating. Mentors from the aspirant's own stream
/// come first when there are any. An unrated mentor sorts last, not as a 0.0
/// average that would wrongly outrank a genuinely low real rating.
List<Mentor> _topMentors(List<Mentor> mentors, {int take = 5}) {
  int byRating(Mentor a, Mentor b) {
    final ra = a.rating ?? -1;
    final rb = b.rating ?? -1;
    if (ra != rb) return rb.compareTo(ra);
    return b.reviewCount.compareTo(a.reviewCount);
  }

  final available = mentors.where((m) => m.isAvailable).toList()
    ..sort(byRating);
  final rest = mentors.where((m) => !m.isAvailable).toList()..sort(byRating);
  return [...available, ...rest].take(take).toList();
}

final homeMentorsProvider = Provider.autoDispose<List<Mentor>>((ref) {
  final myStream = ref.watch(myProfileProvider).asData?.value.stream;
  final stream = (myStream != null && kStreamOptions.contains(myStream))
      ? myStream
      : null;
  final all =
      ref.watch(mentorsListProvider(kNoMentorFilters)).asData?.value ??
      const <Mentor>[];
  final mine = stream == null
      ? const <Mentor>[]
      : (ref
                .watch(
                  mentorsListProvider((
                    stream: stream,
                    qualification: null,
                    specialization: null,
                    language: null,
                  )),
                )
                .asData
                ?.value ??
            const <Mentor>[]);
  return _topMentors(mine.isNotEmpty ? mine : all);
});

/// Story posts from the last 24 hours, newest first, like a status that
/// disappears after a day. They are the same posts as in the community feed
/// (type "Story"); the row shows each author once, and only the circle expires.
final storyPostsProvider = FutureProvider.autoDispose<List<ScopePost>>((
  ref,
) async {
  final page = await ref.watch(communityApiProvider).list(type: PostType.story);
  final cutoff = DateTime.now().subtract(const Duration(hours: 24));
  return page.posts.where((p) => p.createdAt.isAfter(cutoff)).toList();
});

const _tints = [
  Color(0xFF4C9E97),
  Color(0xFF2E6B78),
  Color(0xFF2F6FD6),
  Color(0xFF534AB7),
  Color(0xFFC2573B),
];

/// One page of a story: either a person's story post (drawn on that post's own
/// theme) or a mentor's short introduction.
class _Slide {
  const _Slide({
    this.title,
    required this.body,
    this.colors,
    this.ink,
    this.postId,
    this.meta,
    this.moment,
    this.font = PostFont.classic,
    this.level = kDefaultSizeLevel,
  });

  /// The font and text size the author chose.
  final PostFont font;
  final int level;

  /// Set for a campus-moment story: prompt, mood, stars and one line.
  final StoryMoment? moment;

  final String? title;
  final String body;

  /// Set for a story post: the post's own background and text colours.
  final List<Color>? colors;
  final Color? ink;
  final String? postId;
  final String? meta;
}

class _Story {
  const _Story({
    required this.id,
    required this.name,
    required this.caption,
    required this.avatarUrl,
    required this.verified,
    required this.tint,
    required this.slides,
    this.isMentor = false,
    this.mine = false,
    this.hasPosts = false,
    this.callsOn = false,
  });

  /// A mentor who is taking call bookings right now (their own switch, not
  /// "online"); the viewer then offers a one-tap call.
  final bool callsOn;

  final String id;
  final String name;
  final String caption;
  final String? avatarUrl;
  final bool verified;
  final Color tint;
  final List<_Slide> slides;
  final bool isMentor;
  final bool mine;

  /// True when the person actually posted a story (not just a mentor intro).
  final bool hasPosts;
}

_Story _introStoryFor(Mentor m, int i, {bool callsOn = false}) {
  final first = m.displayName.split(' ').first;
  final about = (m.bio ?? '').trim();
  return _Story(
    id: m.id,
    name: first,
    caption:
        m.specialization ??
        m.qualification ??
        m.stream ??
        m.specialty ??
        'Mentor',
    avatarUrl: m.avatarUrl,
    verified: m.isVerified,
    tint: _tints[i % _tints.length],
    isMentor: true,
    callsOn: callsOn && m.isAvailable,
    slides: [
      _Slide(
        title: 'Hi, I am $first',
        body: about.isNotEmpty
            ? about
            : 'Ask me anything about my college and course.',
      ),
      _Slide(
        title: 'Talk to me',
        body:
            'Open my profile to chat or book a short call${m.university != null ? '. I study at ${m.university}' : ''}.',
      ),
    ],
  );
}

/// Everyone who posted a story, one circle each (oldest story first inside the
/// viewer, like Instagram), then mentors who have not posted one.
List<_Story> _buildStories(
  List<ScopePost> posts,
  List<Mentor> mentors, {
  Set<String> callsOnIds = const {},
}) {
  final byAuthor = <String, List<ScopePost>>{};
  for (final p in posts) {
    byAuthor.putIfAbsent(p.author.id, () => []).add(p);
  }
  final stories = <_Story>[];
  var i = 0;
  for (final entry in byAuthor.entries) {
    final list = entry.value.reversed.toList(); // oldest first
    final a = list.first.author;
    stories.add(
      _Story(
        id: a.id,
        name: a.displayName.split(' ').first,
        caption: a.detail.isNotEmpty ? a.detail : a.roleLabel,
        avatarUrl: a.avatarUrl,
        verified: a.isMentor && a.isVerified,
        // A strong colour for the circle's letter, never a pale theme colour.
        tint: _tints[i % _tints.length],
        isMentor: a.isMentor,
        callsOn: a.isMentor && callsOnIds.contains(a.id),
        mine: list.any((p) => p.mine),
        hasPosts: true,
        slides: [
          for (final p in list)
            _Slide(
              moment: StoryMoment.decode(p.text),
              body: stripRichMarkers(
                p.text,
              ).replaceAllMapped(RegExp(r'\*(.+?)\*'), (m) => m[1]!),
              font: postFontAt(fontOf(p.theme)),
              level: p.size,
              colors: p.scopeTheme.colors,
              ink: p.scopeTheme.ink,
              postId: p.id,
              meta: timeAgo(p.createdAt),
            ),
        ],
      ),
    );
    i++;
  }
  for (final m in mentors) {
    if (byAuthor.containsKey(m.id)) continue;
    stories.add(_introStoryFor(m, i++, callsOn: callsOnIds.isNotEmpty));
  }
  return stories;
}

/// The stories row at the top of Home, like Instagram: "Your story" first, then
/// everyone who posted a story (scroll sideways; a ring means there is
/// something new), then mentors you can meet. Tapping a circle plays that
/// person's stories one after another.
class MentorStoriesRow extends ConsumerStatefulWidget {
  const MentorStoriesRow({super.key});

  @override
  ConsumerState<MentorStoriesRow> createState() => _MentorStoriesRowState();
}

class _MentorStoriesRowState extends ConsumerState<MentorStoriesRow> {
  /// People whose stories this viewer has watched (until the app restarts).
  static final _seen = <String>{};

  Future<void> _open(List<_Story> stories, int start) async {
    var deleted = false;
    await Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, __, ___) => _StoryViewer(
          stories: stories,
          start: start,
          // Only an aspirant books calls; a mentor never calls another mentor.
          canTalk:
              ref.read(authControllerProvider).user?.role == UserRole.aspirant,
          onTalk: _talk,
          onSeen: (s) {
            if (s.hasPosts) _seen.add(s.id);
          },
          // Only the author's own story can be deleted; the server checks too.
          onDelete: (postId) async {
            try {
              await ref.read(communityApiProvider).delete(postId);
            } on CommunityException {
              return false;
            }
            deleted = true;
            ref.invalidate(storyPostsProvider);
            return true;
          },
        ),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
    if (!mounted) return;
    setState(() {});
    if (deleted) showAppSnackBar(context, 'Story deleted.');
  }

  /// Opens the call-request sheet for the mentor whose story was playing.
  void _talk(_Story s) {
    final all =
        ref.read(mentorsListProvider(kNoMentorFilters)).asData?.value ??
        const <Mentor>[];
    final windows = all
        .where((m) => m.id == s.id)
        .map((m) => m.availableDays)
        .firstOrNull;
    showCallRequestSheet(
      context,
      ref,
      mentorId: s.id,
      mentorName: s.name,
      mentorWindows: windows ?? const [],
    );
  }

  @override
  Widget build(BuildContext context) {
    final mentors = ref.watch(homeMentorsProvider);
    final posts = ref.watch(storyPostsProvider).asData?.value ?? const [];
    final me = ref.watch(myProfileProvider).asData?.value;
    final everyone =
        ref.watch(mentorsListProvider(kNoMentorFilters)).asData?.value ??
        const <Mentor>[];
    // "Calls on" only means something to an aspirant: a mentor can't book a call.
    final isAspirant =
        ref.watch(authControllerProvider).user?.role == UserRole.aspirant;
    var stories = _buildStories(
      posts,
      mentors,
      callsOnIds: {
        if (isAspirant)
          for (final m in everyone)
            if (m.isAvailable) m.id,
      },
    );

    // "Your story" is always first; unseen stories come before seen ones.
    final mineIdx = stories.indexWhere((s) => s.mine);
    final mine = mineIdx >= 0 ? stories.removeAt(mineIdx) : null;
    stories = [
      ...stories.where((s) => s.hasPosts && !_seen.contains(s.id)),
      ...stories.where((s) => s.hasPosts && _seen.contains(s.id)),
      ...stories.where((s) => !s.hasPosts),
    ];
    final viewable = [?mine, ...stories];

    void addStory() => composeFromHome(context, ref, type: PostType.story);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Stories',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            TextButton(
              onPressed: () => context.go('/mentors'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: AppColors.primaryDark,
              ),
              child: const Text(
                'All mentors',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 106,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
                PointerDeviceKind.trackpad,
              },
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: viewable.length + (mine == null ? 1 : 0),
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                // No story of mine yet: the first circle adds one.
                if (mine == null && i == 0) {
                  return _Bubble(
                    name: 'Your story',
                    caption: 'Add',
                    avatarName: me?.displayName ?? 'You',
                    avatarUrl: me?.avatarUrl,
                    tint: AppColors.primary,
                    ring: _Ring.none,
                    plus: true,
                    onTap: addStory,
                  );
                }
                final idx = mine == null ? i - 1 : i;
                final s = viewable[idx];
                final isMine = s.mine;
                return _Bubble(
                  name: isMine ? 'Your story' : s.name,
                  caption: isMine ? 'View' : s.caption,
                  avatarName: s.name,
                  avatarUrl: s.avatarUrl,
                  tint: s.tint,
                  verified: s.verified,
                  callsOn: s.callsOn,
                  ring: !s.hasPosts
                      ? _Ring.intro
                      : _seen.contains(s.id) || isMine
                      ? _Ring.seen
                      : _Ring.fresh,
                  plus: isMine,
                  onPlus: isMine ? addStory : null,
                  onTap: () => _open(viewable, idx),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

enum _Ring { none, fresh, seen, intro }

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.name,
    required this.caption,
    required this.avatarName,
    required this.avatarUrl,
    required this.tint,
    required this.ring,
    required this.onTap,
    this.verified = false,
    this.callsOn = false,
    this.plus = false,
    this.onPlus,
  });

  /// Shows a small phone badge: this mentor is taking call bookings.
  final bool callsOn;

  final String name;
  final String caption;
  final String avatarName;
  final String? avatarUrl;
  final Color tint;
  final bool verified;
  final _Ring ring;
  final bool plus;
  final VoidCallback onTap;

  /// Tapping the little "+" (when the circle itself opens the viewer).
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    final avatar = (avatarUrl ?? '').isNotEmpty
        ? AppAvatar(
            name: avatarName,
            size: 48,
            solid: true,
            avatarUrl: avatarUrl,
          )
        : Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tint.withValues(alpha: 0.14),
            ),
            child: Text(
              avatarName.isEmpty ? '?' : avatarName[0].toUpperCase(),
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: tint,
              ),
            ),
          );

    final Widget ringed = switch (ring) {
      // A new story: Uniscope teal-to-amber ring with a white gap.
      _Ring.fresh => Container(
        padding: const EdgeInsets.all(2.5),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(
            colors: [
              Color(0xFF4C9E97),
              Color(0xFFE2A93B),
              Color(0xFFD85A30),
              Color(0xFF4C9E97),
            ],
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: avatar,
        ),
      ),
      _Ring.seen => Container(
        padding: const EdgeInsets.all(4.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFCBD5D3), width: 2),
        ),
        child: avatar,
      ),
      _Ring.intro => Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: tint.withValues(alpha: 0.55), width: 1.5),
        ),
        child: avatar,
      ),
      _Ring.none => Padding(padding: const EdgeInsets.all(4.5), child: avatar),
    };

    return Semantics(
      button: true,
      label: '$name. $caption',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 64,
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  ringed,
                  if (callsOn && !plus)
                    Positioned(
                      left: -2,
                      bottom: -1,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1D9E75),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.call_rounded,
                          size: 11,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  if (plus)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: GestureDetector(
                        onTap: onPlus ?? onTap,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    )
                  else if (verified)
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: Container(
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.verified_rounded,
                          size: 19,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StoryViewer extends StatefulWidget {
  const _StoryViewer({
    required this.stories,
    required this.start,
    required this.onSeen,
    required this.canTalk,
    required this.onTalk,
    required this.onDelete,
  });
  final List<_Story> stories;
  final int start;

  /// Deletes the story post with this id; true when it worked.
  final Future<bool> Function(String postId) onDelete;

  /// Whether the viewer may book a call (aspirants only) and what to do when
  /// they tap "Talk to …" (runs after the viewer closes).
  final bool canTalk;
  final void Function(_Story story) onTalk;

  /// Called for each person whose story is shown.
  final void Function(_Story story) onSeen;

  @override
  State<_StoryViewer> createState() => _StoryViewerState();
}

class _StoryViewerState extends State<_StoryViewer>
    with SingleTickerProviderStateMixin {
  late int _story = widget.start;
  int _slide = 0;
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 5))
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) _next();
        });

  @override
  void initState() {
    super.initState();
    widget.onSeen(_s);
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  _Story get _s => widget.stories[_story];

  void _next() {
    if (_slide < _s.slides.length - 1) {
      setState(() => _slide++);
      _c.forward(from: 0);
    } else if (_story < widget.stories.length - 1) {
      setState(() {
        _story++;
        _slide = 0;
      });
      widget.onSeen(_s);
      _c.forward(from: 0);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _prev() {
    if (_slide > 0) {
      setState(() => _slide--);
    } else if (_story > 0) {
      setState(() {
        _story--;
        _slide = 0;
      });
      widget.onSeen(_s);
    }
    _c.forward(from: 0);
  }

  /// Press and hold pauses the story, like Instagram; a quick tap still goes
  /// to the next or previous one.
  final _hold = Stopwatch();

  void _holdStart() {
    _hold
      ..reset()
      ..start();
    _c.stop();
  }

  void _holdEnd(TapUpDetails d) {
    _hold.stop();
    final held = _hold.elapsed > const Duration(milliseconds: 250);
    if (held) {
      _c.forward();
    } else if (d.localPosition.dx < MediaQuery.of(context).size.width / 3) {
      _prev();
    } else {
      _next();
    }
  }

  Future<void> _delete(_Slide slide) async {
    final postId = slide.postId;
    if (postId == null) return;
    _c.stop();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this story?'),
        content: const Text('It will be removed for everyone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (ok != true) {
      _c.forward();
      return;
    }
    if (await widget.onDelete(postId)) {
      if (mounted) Navigator.of(context).maybePop();
    } else if (mounted) {
      showAppSnackBar(context, 'Could not delete the story. Try again.');
      _c.forward();
    }
  }

  /// A mentor's avatar and name open their profile. Your own story and a
  /// student's story have no profile page to open, so they do nothing.
  VoidCallback? get _profileTap => _s.isMentor && !_s.mine
      ? () {
          final router = GoRouter.of(context);
          Navigator.of(context).pop();
          router.push('/mentors/${_s.id}');
        }
      : null;

  void _openTarget(_Slide slide) {
    final router = GoRouter.of(context);
    final path = slide.postId != null && slide.moment == null
        ? '/community/post/${slide.postId}'
        : '/mentors/${_s.id}';
    Navigator.of(context).pop();
    router.push(path);
  }

  @override
  Widget build(BuildContext context) {
    final slide = _s.slides[_slide];
    final isPost = slide.postId != null && slide.moment == null;
    final ink = slide.ink ?? Colors.white;
    final colors =
        slide.colors ??
        [_s.tint, Color.lerp(_s.tint, const Color(0xFF0F2A3A), 0.6)!];
    return Scaffold(
      backgroundColor: colors.first,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _holdStart(),
        onTapUp: _holdEnd,
        onTapCancel: () {
          if (!_c.isCompleted) _c.forward();
        },
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 300) Navigator.of(context).maybePop();
        },
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: colors.length == 1
                  ? [colors.first, colors.first]
                  : colors,
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedBuilder(
                    animation: _c,
                    builder: (_, __) => Row(
                      children: [
                        for (var i = 0; i < _s.slides.length; i++)
                          Expanded(
                            child: Container(
                              height: 3,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: ink.withValues(alpha: 0.28),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: i < _slide
                                    ? 1
                                    : i == _slide
                                    ? _c.value
                                    : 0,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: ink,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _profileTap,
                        child: AppAvatar(
                          name: _s.name,
                          size: 40,
                          solid: true,
                          avatarUrl: _s.avatarUrl,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _profileTap,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _s.mine ? 'Your story' : _s.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: ink,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  if (_s.verified) ...[
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.verified_rounded,
                                      size: 16,
                                      color: ink,
                                    ),
                                  ],
                                  if (slide.meta != null) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      slide.meta!,
                                      style: TextStyle(
                                        color: ink.withValues(alpha: 0.7),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                _s.caption,
                                style: TextStyle(
                                  color: ink.withValues(alpha: 0.75),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_s.mine && slide.postId != null)
                        IconButton(
                          tooltip: 'Delete story',
                          onPressed: () => _delete(slide),
                          icon: Icon(Icons.delete_outline_rounded, color: ink),
                        ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: Icon(Icons.close_rounded, color: ink),
                      ),
                    ],
                  ),
                  const Spacer(),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: slide.moment != null
                        ? SizedBox(
                            key: ValueKey('$_story-$_slide'),
                            width: double.infinity,
                            child: StoryMomentCard(
                              moment: slide.moment!,
                              colors: colors,
                              ink: ink,
                              big: true,
                              font: slide.font,
                              level: slide.level,
                            ),
                          )
                        : Column(
                            key: ValueKey('$_story-$_slide'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (slide.title != null) ...[
                                Text(
                                  slide.title!,
                                  style: TextStyle(
                                    color: ink,
                                    fontSize: 32,
                                    height: 1.1,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              Text(
                                slide.body,
                                maxLines: 12,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: ink,
                                  fontSize: isPost ? 26 : 17,
                                  height: isPost ? 1.3 : 1.4,
                                  fontWeight: isPost
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 22),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      if (widget.canTalk && _s.callsOn && !_s.mine)
                        Material(
                          color: Colors.transparent,
                          shape: StadiumBorder(side: BorderSide(color: ink)),
                          child: InkWell(
                            customBorder: const StadiumBorder(),
                            onTap: () {
                              final story = _s;
                              Navigator.of(context).pop();
                              widget.onTalk(story);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.call_rounded,
                                    size: 18,
                                    color: ink,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Talk to ${_s.name} · ${uniminutesLabel(slotUniminutes(kCallSlotMinutes.first))}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if ((isPost || _s.isMentor) && !_s.mine)
                        Material(
                          color: ink,
                          borderRadius: BorderRadius.circular(99),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(99),
                            onTap: () => _openTarget(slide),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    isPost ? 'Open post' : 'View profile',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      color: colors.first,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 18,
                                    color: colors.first,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const Spacer(flex: 2),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
