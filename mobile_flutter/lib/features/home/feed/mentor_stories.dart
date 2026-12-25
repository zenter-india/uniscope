import 'dart:async';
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
import '../../sessions/session_list_screen.dart' show sessionsListProvider;
import '../../mentors/mentor_list_screen.dart'
    show kNoMentorFilters, mentorsListProvider;
import 'coach_targets.dart';
import 'compose_fab.dart' show composeFromHome;
import 'reaction_badge.dart' show ReactionBadge;
import 'story_reply.dart';
import 'rich_text.dart';
import 'scope_post.dart';
import 'story_composer.dart' show StoryMomentCard;
import 'story_moment.dart';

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

/// The signed-in person's own stories from the last 24 hours (the ring and the
/// viewer on their Profile). Asked for on its own, so it never depends on the
/// shared Home page of stories having room for them.
final ownStoriesProvider = FutureProvider.autoDispose<List<ScopePost>>((
  ref,
) async {
  final page = await ref
      .watch(communityApiProvider)
      .list(type: PostType.story, mine: true);
  return _lastDay(page.posts);
});

/// One mentor's stories from the last 24 hours (the ring and the viewer on
/// their public page); only mentors have public pages, so only they are listed.
final storiesByProvider = FutureProvider.autoDispose
    .family<List<ScopePost>, String>((ref, authorId) async {
      final page = await ref
          .watch(communityApiProvider)
          .list(type: PostType.story, authorId: authorId);
      return _lastDay(page.posts);
    });

List<ScopePost> _lastDay(List<ScopePost> posts) {
  final cutoff = DateTime.now().subtract(const Duration(hours: 24));
  return posts.where((p) => p.createdAt.isAfter(cutoff)).toList();
}

/// Reloads every list of stories (Home, the own Profile and public pages) after
/// a story was posted, deleted or pulled to refresh.
void refreshStories(WidgetRef ref) {
  ref.invalidate(storyPostsProvider);
  ref.invalidate(ownStoriesProvider);
  ref.invalidate(storiesByProvider);
}

/// True once a list of stories has loaded with at least one story in it. Used
/// as `ref.watch(ownStoriesProvider.select(hasStory))` for the ring on a photo.
/// (A plain function, not a provider of its own: a provider built on another
/// one was re-run in the middle of a frame when the Profile came back on screen
/// after a story was deleted.)
bool hasStory(AsyncValue<List<ScopePost>> stories) =>
    stories.asData?.value.isNotEmpty ?? false;

/// Plays the signed-in person's own story full screen (opened from the photo
/// on their Profile). Nobody is replied to here and no call is offered; the
/// author can delete a slide, as on Home.
Future<void> openOwnStory(BuildContext context, WidgetRef ref) async {
  final posts =
      ref.read(ownStoriesProvider).asData?.value ?? const <ScopePost>[];
  final stories = _buildStories(posts);
  if (stories.isEmpty) return;
  final deleted = await _playStories(
    context,
    ref,
    stories,
    0,
    canTalk: false,
    loadSessions: false,
  );
  if (deleted && context.mounted) showAppSnackBar(context, 'Story deleted.');
}

/// Plays one person's story full screen, as from the Home row: a viewer can
/// reply or react, and a student gets a one-tap call when [callsOn] (the
/// mentor is taking call bookings). Opened from the photo on their public page.
Future<void> openStoryOf(
  BuildContext context,
  WidgetRef ref,
  String authorId, {
  bool callsOn = false,
}) async {
  final posts =
      ref.read(storiesByProvider(authorId)).asData?.value ??
      const <ScopePost>[];
  final stories = _buildStories(posts, callsOnIds: {if (callsOn) authorId});
  if (stories.isEmpty) return;
  final deleted = await _playStories(
    context,
    ref,
    stories,
    0,
    // Only an aspirant books calls; a mentor never calls another mentor.
    canTalk: ref.read(authControllerProvider).user?.role == UserRole.aspirant,
  );
  if (deleted && context.mounted) showAppSnackBar(context, 'Story deleted.');
}

/// Opens the full-screen viewer on [stories] and returns whether a slide was
/// deleted. Shared by the Home row, the own Profile and a public page, so a
/// story behaves the same wherever it is opened from.
Future<bool> _playStories(
  BuildContext context,
  WidgetRef ref,
  List<_Story> stories,
  int start, {
  required bool canTalk,
  void Function(_Story story)? onSeen,
  bool loadSessions = true,
}) async {
  var deleted = false;
  void Function()? stopKeeping;
  if (loadSessions) {
    // The reply bar needs the chats list (a mentor can reply to a student only
    // when they share a session): keep it loaded while the viewer is open.
    final keep = ref.listenManual(sessionsListProvider, (_, __) {});
    stopKeeping = keep.close;
    try {
      await ref.read(sessionsListProvider.future);
    } catch (_) {}
  }
  if (!context.mounted) {
    stopKeeping?.call();
    return false;
  }
  await Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => _StoryViewer(
        stories: stories,
        start: start,
        canTalk: canTalk,
        onTalk: (s) => _talkTo(context, ref, s),
        canReplyTo: (s) => _viewerCanReply(ref, s),
        onReply: (s, slide, {text, reaction}) =>
            _replyToStory(ref, s, slide, text: text, reaction: reaction),
        onSeen: onSeen ?? (_) {},
        // Only the author's own story can be deleted; the server checks too.
        onDelete: (postId) async {
          try {
            await ref.read(communityApiProvider).delete(postId);
          } on CommunityException {
            return false;
          }
          deleted = true;
          refreshStories(ref);
          return true;
        },
      ),
      transitionsBuilder: (_, a, __, child) =>
          FadeTransition(opacity: a, child: child),
    ),
  );
  stopKeeping?.call();
  return deleted;
}

/// Whether the viewer can message this person from their story: a student
/// can message any mentor, a mentor any other mentor, and a mentor a student
/// only when they already share a session.
bool _viewerCanReply(WidgetRef ref, _Story s) {
  if (s.mine) return false;
  final me = ref.read(authControllerProvider).user;
  if (me == null) return false;
  final sessions = ref.read(sessionsListProvider).asData?.value;
  return canReplyToStory(
    viewerRole: me.role,
    viewerIsOfficial: me.isOfficial,
    storyIsMine: s.mine,
    authorIsMentor: s.isMentor,
    sharesSessionWithAuthor:
        sessions?.any((x) => x.aspirantId == s.id) ?? false,
  );
}

/// Sends a typed reply or a reaction. A reaction is also kept on the story
/// post itself (so the author sees it with the others); the message goes to
/// the author's chat in the background. Returns a message to show when it
/// failed, null when it worked.
Future<String?> _replyToStory(
  WidgetRef ref,
  _Story story,
  _Slide slide, {
  String? text,
  Reaction? reaction,
}) async {
  final postId = slide.postId;
  try {
    if (reaction != null && postId != null && slide.moment == null) {
      await ref.read(communityApiProvider).react(postId, reaction);
    }
  } on CommunityException catch (e) {
    return e.message;
  } catch (_) {
    return 'Could not send that. Try again.';
  }
  if (!_viewerCanReply(ref, story)) return null;
  final body = text ?? reaction?.label;
  if (body == null || body.trim().isEmpty) return null;
  return sendStoryReply(
    ref,
    authorId: story.id,
    authorIsMentor: story.isMentor,
    // Every posted story (a campus moment too) is shown above the message
    // in the chat.
    postId: postId,
    text: body.trim(),
    reaction: reaction,
  );
}

/// Opens the call-request sheet for the mentor whose story was playing.
void _talkTo(BuildContext context, WidgetRef ref, _Story s) {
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

const _tints = [
  Color(0xFF4C9E97),
  Color(0xFF2E6B78),
  Color(0xFF2F6FD6),
  Color(0xFF534AB7),
  Color(0xFFC2573B),
];

/// One page of a story: a person's story post, drawn on that post's own theme.
class _Slide {
  const _Slide({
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

  /// True when the person posted a story (always, now that mentors have no built-in intro).
  final bool hasPosts;
}

/// Everyone who posted a story, one circle each (oldest story first inside the
/// viewer, like Instagram).
List<_Story> _buildStories(
  List<ScopePost> posts, {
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
  return stories;
}

/// The stories row at the top of Home, like Instagram: "Your story" first, then
/// everyone who posted a story (scroll sideways; a ring means there is
/// something new). Tapping a circle plays that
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
    final deleted = await _playStories(
      context,
      ref,
      stories,
      start,
      // Only an aspirant books calls; a mentor never calls another mentor.
      canTalk: ref.read(authControllerProvider).user?.role == UserRole.aspirant,
      onSeen: (s) {
        if (s.hasPosts) _seen.add(s.id);
      },
    );
    if (!mounted) return;
    setState(() {});
    if (deleted) showAppSnackBar(context, 'Story deleted.');
  }

  @override
  Widget build(BuildContext context) {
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
                  fontSize: 13,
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
                minimumSize: const Size(0, 22),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'All mentors',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 104,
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
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                // No story of mine yet: the first circle adds one.
                if (mine == null && i == 0) {
                  return KeyedSubtree(
                    key: CoachTargets.story,
                    child: _Bubble(
                      name: 'Your story',
                      caption: 'Add',
                      avatarName: me?.displayName ?? 'You',
                      avatarUrl: me?.avatarUrl,
                      tint: AppColors.primary,
                      ring: _Ring.none,
                      plus: true,
                      onTap: addStory,
                    ),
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
            size: 56,
            solid: true,
            avatarUrl: avatarUrl,
          )
        : Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tint.withValues(alpha: 0.14),
            ),
            child: Text(
              avatarName.isEmpty ? '?' : avatarName[0].toUpperCase(),
              style: TextStyle(
                fontSize: 22,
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
          width: 72,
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
              const SizedBox(height: 3),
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
    required this.canReplyTo,
    required this.onReply,
  });
  final List<_Story> stories;

  /// Whether a reply bar is offered under this person's story, and how a reply
  /// or reaction is sent (returns an error message, or null when it worked).
  final bool Function(_Story story) canReplyTo;
  final Future<String?> Function(
    _Story story,
    _Slide slide, {
    String? text,
    Reaction? reaction,
  })
  onReply;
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
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late int _story = widget.start;
  int _slide = 0;
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 5))
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) _next();
        });

  final _replyText = TextEditingController();
  final _replyFocus = FocusNode();
  Timer? _noteTimer;
  String? _note;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.onSeen(_s);
    _c.forward();
    _replyFocus.addListener(() {
      // The story waits while you type, like Instagram.
      if (_replyFocus.hasFocus) {
        _c.stop();
      } else {
        _keyboardSeen = false;
        if (mounted && !_c.isCompleted) _c.forward();
      }
    });
  }

  /// True once the keyboard has actually appeared for the current focus.
  bool _keyboardSeen = false;

  /// Closing the keyboard with the phone's Back button hides it but leaves
  /// the text box focused, so the story would stay paused for good. When the
  /// keyboard goes away, let go of the box so the story plays again.
  @override
  void didChangeMetrics() {
    if (!mounted || !_replyFocus.hasFocus) return;
    final bottom = View.of(context).viewInsets.bottom;
    if (bottom > 0) {
      _keyboardSeen = true;
    } else if (_keyboardSeen) {
      _replyFocus.unfocus();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _noteTimer?.cancel();
    _replyText.dispose();
    _replyFocus.dispose();
    _c.dispose();
    super.dispose();
  }

  void _flash(String note) {
    _noteTimer?.cancel();
    setState(() => _note = note);
    _noteTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _note = null);
    });
  }

  /// Sends what was typed (or a tapped reaction) without leaving the story.
  Future<void> _sendReply(_Slide slide, {Reaction? reaction}) async {
    final text = reaction == null ? _replyText.text.trim() : null;
    if (reaction == null && (text == null || text.isEmpty)) return;
    final story = _s;
    if (reaction == null) {
      _replyText.clear();
      _replyFocus.unfocus();
    }
    final canDm = widget.canReplyTo(story);
    _flash(
      reaction != null
          ? (canDm ? 'Reaction sent' : 'Reacted')
          : 'Sent to ${story.name}',
    );
    final error = await widget.onReply(
      story,
      slide,
      text: text,
      reaction: reaction,
    );
    if (error != null && mounted) {
      setState(() => _note = null);
      showAppSnackBar(context, error);
    }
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
    if (_replyFocus.hasFocus) {
      // A tap outside the reply bar only puts the keyboard away.
      _replyFocus.unfocus();
      return;
    }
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
    final canReply = widget.canReplyTo(_s);
    // Reactions need a post to react on, or a chat to be sent to.
    final showReply = !_s.mine && (isPost || canReply);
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
        // Tapping the reply box cancels this tap; the story must stay paused
        // then, or it keeps running while you type.
        onTapCancel: () {
          if (!_c.isCompleted && !_replyFocus.hasFocus) _c.forward();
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
                  Expanded(
                    child: Align(
                      alignment: const Alignment(-1, -0.35),
                      child: SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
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
                                    shape: StadiumBorder(
                                      side: BorderSide(color: ink),
                                    ),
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
                                              isPost
                                                  ? 'Open post'
                                                  : 'View profile',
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
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (showReply)
                    _ReplyBar(
                      controller: _replyText,
                      focus: _replyFocus,
                      ink: ink,
                      name: _s.name,
                      canType: canReply,
                      note: _note,
                      onSend: () => _sendReply(slide),
                      onReact: (r) => _sendReply(slide, reaction: r),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bar under a story: quick reactions, then a text box. What is typed (or
/// the reaction tapped) goes to the author's chat in the background, like
/// replying to a story on Instagram.
class _ReplyBar extends StatelessWidget {
  const _ReplyBar({
    required this.controller,
    required this.focus,
    required this.ink,
    required this.name,
    required this.canType,
    required this.note,
    required this.onSend,
    required this.onReact,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final Color ink;
  final String name;

  /// False when there is no chat to send to (a student's story seen by another
  /// student): then only reactions are offered.
  final bool canType;

  /// A short confirmation ("Sent to Priya") shown in place of the reactions.
  final String? note;
  final VoidCallback onSend;
  final ValueChanged<Reaction> onReact;

  static const _quick = [
    Reaction.loved,
    Reaction.celebrate,
    Reaction.support,
    Reaction.insightful,
    Reaction.helpful,
    Reaction.sameHere,
  ];

  @override
  Widget build(BuildContext context) {
    // Taps on the bar are the bar's own: they must not skip the story.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 40,
              child: note != null
                  ? Center(
                      child: Text(
                        note!,
                        style: TextStyle(
                          color: ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final r in _quick)
                          InkResponse(
                            radius: 24,
                            onTap: () => onReact(r),
                            child: ReactionBadge(r, size: 36),
                          ),
                      ],
                    ),
            ),
            if (canType) ...[
              const SizedBox(height: 10),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (_, value, __) {
                  final hasText = value.text.trim().isNotEmpty;
                  return Container(
                    padding: const EdgeInsets.only(left: 16, right: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: ink.withValues(alpha: 0.7)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: controller,
                            focusNode: focus,
                            cursorColor: ink,
                            maxLength: 500,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => onSend(),
                            style: TextStyle(color: ink, fontSize: 15),
                            decoration: InputDecoration(
                              isDense: true,
                              counterText: '',
                              // The app's text fields are filled white by
                              // default. Here the text is light on the story's
                              // colour, so a white fill hid both the hint and
                              // what was typed.
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              hintText: 'Reply to $name...',
                              hintStyle: TextStyle(
                                color: ink.withValues(alpha: 0.75),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Send',
                          onPressed: hasText ? onSend : null,
                          icon: Icon(
                            Icons.send_rounded,
                            color: hasText ? ink : ink.withValues(alpha: 0.4),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}
