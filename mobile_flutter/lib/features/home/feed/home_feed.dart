import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/community_api.dart';
import '../../../core/network/mentors_api.dart';
import '../../../core/network/universities_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'community_feed_controller.dart';
import 'scope_comments_sheet.dart';
import 'scope_composer.dart';
import 'scope_post.dart';
import 'scope_post_card.dart';

// The purple still used by the rest of the Home screen (header, shortcuts).
const kFeedPurple = Color(0xFF6B47DC);
const _lilacMid = Color(0xFFD9CCFF);
const _ink = Color(0xFF1E1B3A);

class _Story {
  const _Story(this.name, this.tag, this.tint, this.slides);
  final String name;
  final String tag;
  final Color tint;
  final List<(String, String)> slides;
}

const _tints = [
  Color(0xFF4C9E97),
  Color(0xFF2FA88A),
  Color(0xFFD9622B),
  Color(0xFF2F6FD6),
  Color(0xFFC93D82),
];




/// The Home community feed (UNI-41): mentor stories, a "share something"
/// card, filters and text-only posts by aspirants and mentors, with
/// reactions, comments, saves and reports. Posts live on the backend
/// (/community) and every post and comment is checked for abusive words.
class HomeFeed extends ConsumerStatefulWidget {
  const HomeFeed({
    super.key,
    this.anchorKey,
    required this.displayName,
    required this.avatarUrl,
    required this.colleges,
    required this.mentors,
  });

  /// Lets a shortcut scroll the Home screen to the feed.
  final GlobalKey? anchorKey;
  final String? displayName;
  final String? avatarUrl;
  final List<University> colleges;
  final List<Mentor> mentors;

  @override
  ConsumerState<HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends ConsumerState<HomeFeed> {
  String get _me => widget.displayName ?? 'You';

  CommunityFeedController get _feed => ref.read(communityFeedProvider.notifier);

  List<_Story> get _stories {
    final fromMentors = widget.mentors.take(5).toList();
    if (fromMentors.isEmpty) return const [];
    return [
      for (var i = 0; i < fromMentors.length; i++)
        _Story(
          fromMentors[i].displayName.split(' ').first,
          fromMentors[i].specialty ?? fromMentors[i].stream ?? 'Mentor',
          _tints[(i + 1) % _tints.length],
          [
            (
              'Hi, I am ${fromMentors[i].displayName.split(' ').first}',
              fromMentors[i].bio?.isNotEmpty == true
                  ? fromMentors[i].bio!
                  : 'Ask me anything about my college and course.',
            ),
            (
              'Talk to me',
              'Open my profile to chat or book a short call.',
            ),
          ],
        ),
    ];
  }

  Future<void> _compose([PostType type = PostType.insight, ScopePost? editing]) async {
    if (ref.read(communityBannedProvider).value ?? false) {
      showAppSnackBar(context, "You can't post in the community right now.");
      return;
    }
    final post = await showScopeComposer(
      context,
      author: _me,
      initialType: type,
      editing: editing,
    );
    if (post == null || !mounted) return;
    _feed.upsert(post);
    showAppSnackBar(context, editing == null ? 'Posted to the community.' : 'Post updated.');
  }

  Future<void> _delete(ScopePost p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this post?'),
        content: const Text('It will be removed from the feed for everyone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _feed.remove(p.id);
    try {
      await ref.read(communityApiProvider).delete(p.id);
      if (mounted) showAppSnackBar(context, 'Post deleted.');
    } on CommunityException catch (e) {
      await _feed.refresh();
      if (mounted) showAppSnackBar(context, e.message);
    }
  }

  void _share(ScopePost p) {
    Clipboard.setData(
      ClipboardData(text: '${plainPostText(p.text)}\n\n- ${p.author.displayName} on Uniscope'),
    );
    showAppSnackBar(context, 'Copied. Paste it anywhere to share.');
  }

  Future<void> _comments(ScopePost p) async {
    final count = await showScopeComments(context, p);
    if (count != null && mounted) _feed.setCommentCount(p.id, count);
  }

  Future<void> _react(ScopePost p, Reaction r) async {
    final err = await _feed.react(p, r);
    if (err != null && mounted) showAppSnackBar(context, err);
  }

  Future<void> _save(ScopePost p) async {
    final err = await _feed.toggleSave(p);
    if (!mounted) return;
    if (err != null) {
      showAppSnackBar(context, err);
    } else if (!p.saved) {
      showAppSnackBar(context, 'Saved. Find it under the Saved filter.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(communityFeedProvider);
    final banned = ref.watch(communityBannedProvider).value ?? false;
    final posts = state.posts;
    final stories = _stories;

    return Column(
      key: widget.anchorKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (stories.isNotEmpty) ...[
          _StoriesRow(
            stories: stories,
            meName: _me,
            meAvatar: widget.avatarUrl,
            onAdd: _compose,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        _PromptCard(
          name: _me,
          avatarUrl: widget.avatarUrl,
          banned: banned,
          onTap: _compose,
        ),
        const SizedBox(height: AppSpacing.md),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: FeedFilter.values.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final f = FeedFilter.values[i];
              final on = f == state.filter;
              return GestureDetector(
                onTap: () => _feed.setFilter(f),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? AppColors.primary : Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: on ? AppColors.primary : AppColors.border),
                  ),
                  child: Text(
                    f.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: on ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (state.loading && posts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (state.error != null && posts.isEmpty)
          _FeedMessage(
            text: state.error!,
            action: 'Try again',
            onAction: _feed.refresh,
          )
        else if (posts.isEmpty)
          _FeedMessage(
            text: switch (state.filter) {
              FeedFilter.saved => 'Nothing saved yet. Tap the bookmark on a post to keep it here.',
              FeedFilter.mine => "You haven't posted yet. Share what you know.",
              _ => 'No posts here yet. Be the first to share.',
            },
          ),
        for (final p in posts)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: ScopePostCard(
              key: ValueKey(p.id),
              post: p,
              onReact: (r) => _react(p, r),
              onSave: () => _save(p),
              onShare: () => _share(p),
              onComments: () => _comments(p),
              onEdit: p.mine ? () => _compose(p.type, p) : null,
              onDelete: p.mine ? () => _delete(p) : null,
              onReport: p.mine ? null : () => showCommunityReportSheet(context, postId: p.id),
            ),
          ),
        if (state.next != null)
          Center(
            child: state.loadingMore
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: CircularProgressIndicator(),
                  )
                : TextButton(onPressed: _feed.loadMore, child: const Text('Show more posts')),
          )
        else if (posts.isNotEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MiniLens(color: AppColors.textMuted),
                  SizedBox(width: 8),
                  Text(
                    'You are all caught up',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _FeedMessage extends StatelessWidget {
  const _FeedMessage({required this.text, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Center(
        child: Column(
          children: [
            const MiniLens(color: AppColors.textMuted, size: 34),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Share something ─────────────────────────

class _PromptCard extends StatelessWidget {
  const _PromptCard({
    required this.name,
    required this.avatarUrl,
    required this.banned,
    required this.onTap,
  });

  final String name;
  final String? avatarUrl;
  final bool banned;
  final Future<void> Function([PostType type, ScopePost? editing]) onTap;

  static const _styles = {
    PostType.insight: (AppColors.primaryLight, AppColors.primaryDark),
    PostType.ask: (Color(0xFFEDE7FF), Color(0xFF4A3F9A)),
    PostType.tip: (Color(0xFFFFE9D6), Color(0xFFB5521B)),
    PostType.story: (Color(0xFFE2F5EC), Color(0xFF1F7A56)),
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(color: Color(0x14102A43), blurRadius: 22, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              AppAvatar(name: name, size: 42, solid: true, avatarUrl: avatarUrl),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => onTap(),
                  child: Container(
                    height: 44,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      children: [
                        const MiniLens(color: AppColors.primaryDark, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            banned ? "You can't post right now" : 'Share what you know...',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.primaryDark, fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!banned) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                for (final t in PostType.values) ...[
                  if (t != PostType.values.first) const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => onTap(t),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _styles[t]!.$1,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(t.icon, size: 17, color: _styles[t]!.$2),
                              const SizedBox(width: 5),
                              Text(
                                t.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _styles[t]!.$2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ───────────────────────────── Stories ─────────────────────────────

class _StoriesRow extends StatelessWidget {
  const _StoriesRow({
    required this.stories,
    required this.meName,
    required this.meAvatar,
    required this.onAdd,
  });

  final List<_Story> stories;
  final String meName;
  final String? meAvatar;
  final VoidCallback onAdd;

  void _view(BuildContext context, int i) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, __, ___) => _StoryViewer(stories: stories, start: i),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 104,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: stories.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (_, i) {
          if (i == 0) {
            return _StoryBubble(
              label: 'Your story',
              onTap: onAdd,
              ring: false,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AppAvatar(name: meName, size: 58, solid: true, avatarUrl: meAvatar),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(Icons.add_rounded, size: 14, color: Colors.white),
                    ),
                  ),
                ],
              ),
            );
          }
          final s = stories[i - 1];
          return _StoryBubble(
            label: s.name,
            onTap: () => _view(context, i - 1),
            ring: true,
            child: _Mono(name: s.name, tint: s.tint, size: 58),
          );
        },
      ),
    );
  }
}

class _StoryBubble extends StatelessWidget {
  const _StoryBubble({
    required this.label,
    required this.onTap,
    required this.ring,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final bool ring;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 70,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: ring
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF9BD0CB), AppColors.primary, Color(0xFF2E6B78)],
                      )
                    : null,
                border: ring ? null : Border.all(color: _lilacMid, width: 2),
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: child,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Mono extends StatelessWidget {
  const _Mono({required this.name, required this.tint, this.size = 40});
  final String name;
  final Color tint;
  final double size;

  @override
  Widget build(BuildContext context) {
    final parts = name
        .replaceAll(RegExp(r'^(Dr\.|Mr\.|Ms\.)\s*'), '')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList();
    final text = parts.take(2).map((w) => w[0]).join().toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tint.withValues(alpha: 0.7), tint],
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.34,
        ),
      ),
    );
  }
}

class _StoryViewer extends StatefulWidget {
  const _StoryViewer({required this.stories, required this.start});
  final List<_Story> stories;
  final int start;

  @override
  State<_StoryViewer> createState() => _StoryViewerState();
}

class _StoryViewerState extends State<_StoryViewer>
    with SingleTickerProviderStateMixin {
  late int _story = widget.start;
  int _slide = 0;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  )..addStatusListener((s) {
      if (s == AnimationStatus.completed) _next();
    });

  @override
  void initState() {
    super.initState();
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
    }
    _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final slide = _s.slides[_slide];
    return Scaffold(
      backgroundColor: _s.tint,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => d.localPosition.dx < MediaQuery.of(context).size.width / 3
            ? _prev()
            : _next(),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_s.tint, Color.lerp(_s.tint, const Color(0xFF1E1B3A), 0.55)!],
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
                                color: Colors.white24,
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
                                    color: Colors.white,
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
                      _Mono(name: _s.name, tint: Colors.white24, size: 38),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _s.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              _s.tag,
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close_rounded, color: Colors.white),
                      ),
                    ],
                  ),
                  const Spacer(),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Column(
                      key: ValueKey('$_story-$_slide'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          slide.$1,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            height: 1.1,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          slide.$2,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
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


