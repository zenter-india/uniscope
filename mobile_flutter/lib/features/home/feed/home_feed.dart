
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/mentors_api.dart';
import '../../../core/network/universities_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';

// White + pastel-purple palette. It belongs to the Home feed only.
const kFeedPurple = Color(0xFF6B47DC);
const _lilac = Color(0xFFEDE7FF);
const _lilacMid = Color(0xFFD9CCFF);
const _ink = Color(0xFF1E1B3A);
const _muted = Color(0xFF6B6890);
const _line = Color(0xFFF0ECFF);

const _shadow = [
  BoxShadow(color: Color(0x1A503CAA), blurRadius: 22, offset: Offset(0, 8)),
];

enum _Kind { tip, college, question, poll, photo, mentor }

class _Comment {
  const _Comment(this.author, this.text, this.time);
  final String author;
  final String text;
  final String time;
}

class _Post {
  _Post({
    required this.id,
    required this.kind,
    required this.author,
    required this.role,
    required this.time,
    required this.tint,
    this.title = '',
    this.body = '',
    this.points = const [],
    this.options = const [],
    this.votes = const [],
    this.tags = const [],
    this.image,
    this.rating,
    this.reviewCount = 0,
    this.onOpen,
    this.openLabel = 'View',
    this.baseLikes = 0,
    this.comments = const [],
  });

  final String id;
  final _Kind kind;
  final String author;
  final String role;
  final String time;
  final Color tint;
  final String title;
  final String body;
  final List<String> points;
  final List<String> options;
  final List<int> votes;
  final List<String> tags;
  final Uint8List? image;
  final double? rating;
  final int reviewCount;
  final VoidCallback? onOpen;
  final String openLabel;
  final int baseLikes;
  final List<_Comment> comments;
}

class _Story {
  const _Story(this.name, this.tag, this.tint, this.slides);
  final String name;
  final String tag;
  final Color tint;
  final List<(String, String)> slides;
}

const _tints = [
  Color(0xFF7C5CE0),
  Color(0xFF2FA88A),
  Color(0xFFD9622B),
  Color(0xFF2F6FD6),
  Color(0xFFC93D82),
];

const _filters = ['For you', 'Mentors', 'Colleges', 'Questions'];

/// The Home community feed: stories, a "create post" card, category filters
/// and posts with working Like / Comment / Share / Save. Posts and stories are
/// sample content held in memory (there is no feed backend); the colleges and
/// mentors in it are the real ones the Home screen already loaded.
class HomeFeed extends StatefulWidget {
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
  State<HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends State<HomeFeed> {
  String _filter = 'For you';
  final _liked = <String>{};
  final _saved = <String>{};
  final _open = <String>{};
  final _comments = <String, List<_Comment>>{};
  final _myVote = <String, int>{};
  final _mine = <_Post>[];

  String get _me => widget.displayName ?? 'You';

  List<_Story> get _stories {
    final fromMentors = widget.mentors.take(5).toList();
    if (fromMentors.isEmpty) {
      return const [
        _Story('Dr. Meera', 'MBBS · AIIMS', Color(0xFF2FA88A), [
          ('Pick the right city', 'Daily life matters for five years.'),
          ('Ask about the hostel', 'Seniors tell you what brochures do not.'),
        ]),
        _Story('Arjun K.', 'B.Tech · IIT M', Color(0xFF2F6FD6), [
          ('Labs stay open late', 'The peer group is the real edge.'),
          ('Placements', 'Look at the median, not the highest offer.'),
        ]),
        _Story('Sana R.', 'Law · NLSIU', Color(0xFFC93D82), [
          ('Moots matter', 'Start early, even in first year.'),
          ('Read the case law', 'Twenty minutes a day adds up.'),
        ]),
      ];
    }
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

  List<_Post> _build() {
    final tip = _Post(
      id: 'tip1',
      kind: _Kind.tip,
      author: 'Dr. Meera Nair',
      role: 'Mentor · MBBS, AIIMS Delhi',
      time: '2h',
      tint: const Color(0xFF2FA88A),
      title: 'What I wish I knew before counselling',
      body: 'Rank is only half the story. Here is how I compared colleges '
          'when my choices were close.',
      points: const [
        'Check clinical exposure: patients per bed, not just bed count',
        'Ask seniors about hostel and stipend reality',
        'Visit the city once if you can',
      ],
      baseLikes: 482,
      comments: const [
        _Comment('Aarav', 'The patients per bed point is gold!', '1h'),
      ],
    );
    final question = _Post(
      id: 'q1',
      kind: _Kind.question,
      author: 'Ishaan Verma',
      role: 'Aspirant · Class 12, PCB',
      time: '1d',
      tint: const Color(0xFF7C5CE0),
      title: 'BDS vs a lower-rank MBBS seat. How would you decide?',
      body: 'I have a BDS seat in a good private college and a government '
          'MBBS seat is possible next round. Honest views please.',
      tags: const ['Dental', 'Medical', 'Counselling'],
      baseLikes: 142,
      comments: const [
        _Comment('Dr. Meera', 'Happy to talk it through on a call.', '20h'),
        _Comment('Karthik', 'BDS here. Know the career path first.', '18h'),
      ],
    );
    final poll = _Post(
      id: 'poll1',
      kind: _Kind.poll,
      author: 'Uniscope Community',
      role: 'Weekly poll',
      time: '8h',
      tint: const Color(0xFFD9622B),
      title: 'What matters most when you pick a college?',
      options: const [
        'Placements and outcomes',
        'Faculty and teaching',
        'Campus life and city',
        'Fees and scholarships',
      ],
      votes: const [412, 268, 174, 231],
      baseLikes: 97,
    );

    _Post collegePost(University u) => _Post(
          id: 'c:${u.id}',
          kind: _Kind.college,
          author: u.name,
          role: 'Recommended for you',
          time: '',
          tint: const Color(0xFF7C5CE0),
          body: u.locationLabel,
          tags: [if (u.stream != null) u.stream!],
          rating: u.rating,
          reviewCount: u.reviewCount,
          baseLikes: 20 + (u.id.hashCode.abs() % 180),
          openLabel: 'View college',
          onOpen: () => _openCollege(u),
        );
    _Post mentorPost(Mentor m, int i) => _Post(
          id: 'm:${m.id}',
          kind: _Kind.mentor,
          author: m.displayName,
          role: m.university?.name ?? 'Mentor',
          time: '',
          tint: _tints[(i + 1) % _tints.length],
          body: m.bio?.isNotEmpty == true
              ? m.bio!
              : 'Ask me about ${m.specialty ?? m.stream ?? 'my course'}.',
          tags: [
            if (m.specialty != null) m.specialty!,
            if (m.stream != null && m.stream != m.specialty) m.stream!,
          ],
          rating: m.rating,
          reviewCount: m.reviewCount,
          baseLikes: 30 + (m.id.hashCode.abs() % 150),
          openLabel: 'View profile',
          onOpen: () => context.push('/mentors/${m.id}'),
        );

    final colleges = widget.colleges.take(2).map(collegePost).toList();
    final mentors = [
      for (var i = 0; i < widget.mentors.take(2).length; i++)
        mentorPost(widget.mentors[i], i),
    ];
    final all = <_Post>[
      ..._mine,
      tip,
      if (colleges.isNotEmpty) colleges[0],
      question,
      if (mentors.isNotEmpty) mentors[0],
      poll,
      if (colleges.length > 1) colleges[1],
      if (mentors.length > 1) mentors[1],
    ];
    return all.where((p) {
      switch (_filter) {
        case 'Mentors':
          return p.kind == _Kind.tip || p.kind == _Kind.mentor;
        case 'Colleges':
          return p.kind == _Kind.college || p.kind == _Kind.poll;
        case 'Questions':
          return p.kind == _Kind.question;
        default:
          return true;
      }
    }).toList();
  }

  void _openCollege(University u) => context.push(
        '/colleges/detail',
        extra: {'universitySlug': u.slug, 'universityName': u.name},
      );

  Future<void> _compose([String initial = 'Question']) async {
    final post = await showModalBottomSheet<_Post>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _Composer(author: _me, initial: initial),
    );
    if (post == null || !mounted) return;
    setState(() {
      _mine.insert(0, post);
      _filter = 'For you';
    });
    showAppSnackBar(context, 'Posted. Only you can see it for now.');
  }

  void _share(_Post p) {
    final text = p.title.isNotEmpty ? p.title : p.author;
    Clipboard.setData(ClipboardData(text: '$text, on Uniscope'));
    showAppSnackBar(context, 'Copied. Paste it to share.');
  }

  void _addComment(_Post p, String text) {
    setState(() {
      (_comments[p.id] ??= []).add(_Comment(_me, text, 'now'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final posts = _build();
    return Column(
      key: widget.anchorKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StoriesRow(
          stories: _stories,
          meName: _me,
          meAvatar: widget.avatarUrl,
          onAdd: () => _compose(),
        ),
        const SizedBox(height: AppSpacing.md),
        _CreateCard(
          name: _me,
          avatarUrl: widget.avatarUrl,
          onTap: _compose,
        ),
        const SizedBox(height: AppSpacing.md),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _filters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final f = _filters[i];
              final on = f == _filter;
              return GestureDetector(
                onTap: () => setState(() => _filter = f),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? kFeedPurple : Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: on ? kFeedPurple : _lilacMid),
                  ),
                  child: Text(
                    f,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: on ? Colors.white : _muted,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (posts.isEmpty)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Center(
              child: Text('Nothing here yet.', style: TextStyle(color: _muted)),
            ),
          ),
        for (final p in posts)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _PostCard(
              key: ValueKey(p.id),
              post: p,
              liked: _liked.contains(p.id),
              saved: _saved.contains(p.id),
              open: _open.contains(p.id),
              comments: [...p.comments, ...?_comments[p.id]],
              myVote: _myVote[p.id],
              onLike: () => setState(
                () => _liked.contains(p.id)
                    ? _liked.remove(p.id)
                    : _liked.add(p.id),
              ),
              onSave: () => setState(
                () => _saved.contains(p.id)
                    ? _saved.remove(p.id)
                    : _saved.add(p.id),
              ),
              onComment: () => setState(
                () => _open.contains(p.id) ? _open.remove(p.id) : _open.add(p.id),
              ),
              onShare: () => _share(p),
              onSend: (t) => _addComment(p, t),
              onVote: (i) => setState(() => _myVote[p.id] = i),
            ),
          ),
      ],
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
                        color: kFeedPurple,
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
                        colors: [Color(0xFFB9A4F8), kFeedPurple, Color(0xFFFF8FB8)],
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

// ───────────────────────── Create post ─────────────────────────────

class _CreateCard extends StatelessWidget {
  const _CreateCard({
    required this.name,
    required this.avatarUrl,
    required this.onTap,
  });

  final String name;
  final String? avatarUrl;
  final Future<void> Function([String initial]) onTap;

  @override
  Widget build(BuildContext context) {
    Widget chip(IconData icon, String label, Color bg, Color fg) => Expanded(
          child: GestureDetector(
            onTap: () => onTap(label),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 18, color: fg),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: _shadow,
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              AppAvatar(name: name, size: 42, solid: true, avatarUrl: avatarUrl),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => onTap('Question'),
                  child: Container(
                    height: 44,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F2FF),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Text(
                      'Ask the community...',
                      style: TextStyle(color: _muted, fontSize: 14),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              chip(Icons.help_outline_rounded, 'Question', _lilac, kFeedPurple),
              const SizedBox(width: 8),
              chip(Icons.image_outlined, 'Photo', const Color(0xFFD8F3E7), const Color(0xFF1F8F66)),
              const SizedBox(width: 8),
              chip(Icons.bar_chart_rounded, 'Poll', const Color(0xFFFFE5D6), const Color(0xFFC2501B)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Composer extends StatefulWidget {
  const _Composer({required this.author, required this.initial});
  final String author;
  final String initial;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  late String _mode = widget.initial;
  final _text = TextEditingController();
  final _opts = [TextEditingController(), TextEditingController()];
  Uint8List? _image;

  @override
  void dispose() {
    _text.dispose();
    for (final o in _opts) {
      o.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final f = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    final bytes = await f?.readAsBytes();
    if (bytes != null && mounted) setState(() => _image = bytes);
  }

  bool get _ready {
    if (_text.text.trim().isEmpty) return false;
    if (_mode == 'Photo') return _image != null;
    if (_mode == 'Poll') {
      return _opts.where((o) => o.text.trim().isNotEmpty).length >= 2;
    }
    return true;
  }

  void _post() {
    final text = _text.text.trim();
    final kind = _mode == 'Poll'
        ? _Kind.poll
        : _mode == 'Photo'
            ? _Kind.photo
            : _Kind.question;
    final opts = _opts.map((o) => o.text.trim()).where((o) => o.isNotEmpty).toList();
    Navigator.of(context).pop(
      _Post(
        id: 'mine${DateTime.now().microsecondsSinceEpoch}',
        kind: kind,
        author: widget.author,
        role: 'You',
        time: 'now',
        tint: kFeedPurple,
        title: kind == _Kind.photo ? '' : text,
        body: kind == _Kind.photo ? text : '',
        options: kind == _Kind.poll ? opts : const [],
        votes: kind == _Kind.poll ? List.filled(opts.length, 0) : const [],
        image: kind == _Kind.photo ? _image : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + inset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Create post',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _ink),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final m in const ['Question', 'Photo', 'Poll'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(m),
                      selected: _mode == m,
                      onSelected: (_) => setState(() => _mode = m),
                      selectedColor: kFeedPurple,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _mode == m ? Colors.white : _muted,
                      ),
                      showCheckmark: false,
                      backgroundColor: _lilac,
                      side: BorderSide.none,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              minLines: 3,
              maxLines: 5,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: _mode == 'Poll'
                    ? 'Ask a poll question'
                    : _mode == 'Photo'
                        ? 'Write a caption'
                        : 'What would you like to ask?',
                filled: true,
                fillColor: const Color(0xFFF6F2FF),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            if (_mode == 'Photo') ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: _pick,
                child: Container(
                  height: 150,
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: _lilac,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: _image == null
                      ? const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_photo_alternate_outlined, size: 34, color: kFeedPurple),
                            SizedBox(height: 6),
                            Text('Choose a photo', style: TextStyle(color: kFeedPurple, fontWeight: FontWeight.w700)),
                          ],
                        )
                      : Image.memory(_image!, fit: BoxFit.cover),
                ),
              ),
            ],
            if (_mode == 'Poll') ...[
              const SizedBox(height: 12),
              for (var i = 0; i < _opts.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: _opts[i],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Option ${i + 1}',
                      filled: true,
                      fillColor: const Color(0xFFF6F2FF),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              if (_opts.length < 4)
                TextButton.icon(
                  onPressed: () => setState(() => _opts.add(TextEditingController())),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add option'),
                ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _ready ? _post : null,
                style: FilledButton.styleFrom(
                  backgroundColor: kFeedPurple,
                  shape: const StadiumBorder(),
                ),
                child: const Text('Post', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────────── Posts ───────────────────────────────

class _PostCard extends StatefulWidget {
  const _PostCard({
    super.key,
    required this.post,
    required this.liked,
    required this.saved,
    required this.open,
    required this.comments,
    required this.myVote,
    required this.onLike,
    required this.onSave,
    required this.onComment,
    required this.onShare,
    required this.onSend,
    required this.onVote,
  });

  final _Post post;
  final bool liked;
  final bool saved;
  final bool open;
  final List<_Comment> comments;
  final int? myVote;
  final VoidCallback onLike;
  final VoidCallback onSave;
  final VoidCallback onComment;
  final VoidCallback onShare;
  final ValueChanged<String> onSend;
  final ValueChanged<int> onVote;

  @override
  State<_PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<_PostCard> {
  final _draft = TextEditingController();

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  void _send() {
    final t = _draft.text.trim();
    if (t.isEmpty) return;
    widget.onSend(t);
    _draft.clear();
  }

  Widget _body(_Post p) {
    switch (p.kind) {
      case _Kind.tip:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFE4DAFF), Color(0xFFC7B6FF)],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MENTOR TIP',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                      color: kFeedPurple,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    p.title,
                    style: const TextStyle(
                      fontSize: 20,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(p.body, style: const TextStyle(fontSize: 14, height: 1.4, color: _muted)),
            const SizedBox(height: 8),
            for (final pt in p.points)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF1F8F66)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(pt, style: const TextStyle(fontSize: 14, color: _ink, height: 1.35)),
                    ),
                  ],
                ),
              ),
          ],
        );
      case _Kind.college:
      case _Kind.mentor:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [p.tint.withValues(alpha: 0.14), p.tint.withValues(alpha: 0.28)],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        p.kind == _Kind.college
                            ? Icons.account_balance_rounded
                            : Icons.record_voice_over_rounded,
                        color: p.tint,
                      ),
                      const SizedBox(width: 8),
                      if (p.rating != null) ...[
                        const Icon(Icons.star_rounded, size: 18, color: Color(0xFFF5B83D)),
                        const SizedBox(width: 3),
                        Text(
                          '${p.rating!.toStringAsFixed(1)} (${p.reviewCount})',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: _ink, fontSize: 13),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, height: 1.35, color: _ink),
                  ),
                  if (p.tags.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in p.tags)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              t,
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.tint),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (p.onOpen != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: p.onOpen,
                  style: FilledButton.styleFrom(
                    backgroundColor: kFeedPurple,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                  ),
                  child: Text(p.openLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ],
        );
      case _Kind.question:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p.title,
              style: const TextStyle(fontSize: 18, height: 1.25, fontWeight: FontWeight.w800, color: _ink),
            ),
            if (p.body.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(p.body, style: const TextStyle(fontSize: 14, height: 1.4, color: _muted)),
            ],
            if (p.tags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in p.tags)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _lilac,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text('#$t', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kFeedPurple)),
                    ),
                ],
              ),
            ],
          ],
        );
      case _Kind.photo:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (p.image != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.memory(p.image!, width: double.infinity, height: 220, fit: BoxFit.cover),
              ),
            if (p.body.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(p.body, style: const TextStyle(fontSize: 14, height: 1.4, color: _ink)),
            ],
          ],
        );
      case _Kind.poll:
        final voted = widget.myVote;
        final votes = [
          for (var i = 0; i < p.votes.length; i++) p.votes[i] + (voted == i ? 1 : 0),
        ];
        final total = votes.fold<int>(0, (a, b) => a + b);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p.title,
              style: const TextStyle(fontSize: 18, height: 1.25, fontWeight: FontWeight.w800, color: _ink),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < p.options.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GestureDetector(
                  onTap: voted == null ? () => widget.onVote(i) : null,
                  child: Container(
                    height: 46,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: voted == i ? kFeedPurple : _lilacMid),
                    ),
                    child: Stack(
                      children: [
                        if (voted != null)
                          Positioned.fill(
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: total == 0 ? 0 : votes[i] / total),
                              duration: const Duration(milliseconds: 700),
                              curve: Curves.easeOutCubic,
                              builder: (_, v, __) => Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: v,
                                  child: Container(color: _lilac),
                                ),
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p.options[i],
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: voted == i ? kFeedPurple : _ink,
                                  ),
                                ),
                              ),
                              if (voted != null && total > 0)
                                Text(
                                  '${(votes[i] * 100 / total).round()}%',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: _ink),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Text('$total votes', style: const TextStyle(fontSize: 12, color: _muted)),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.post;
    final likes = p.baseLikes + (widget.liked ? 1 : 0);
    Widget action(IconData icon, String label, VoidCallback onTap, {Color? color, bool bounce = false}) =>
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedScale(
                      scale: bounce ? 1.25 : 1,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutBack,
                      child: Icon(icon, size: 20, color: color ?? _muted),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color ?? _muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: _shadow,
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Mono(name: p.author, tint: p.tint, size: 42),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: _ink),
                    ),
                    Text(
                      p.time.isEmpty ? p.role : '${p.role} · ${p.time}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: widget.saved ? 'Remove from saved' : 'Save post',
                onPressed: widget.onSave,
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    widget.saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                    key: ValueKey(widget.saved),
                    color: widget.saved ? kFeedPurple : _muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _body(p),
          const SizedBox(height: 10),
          Text(
            '$likes likes · ${widget.comments.length} comments',
            style: const TextStyle(fontSize: 12, color: _muted),
          ),
          const Divider(height: 14, color: _line),
          Row(
            children: [
              action(
                widget.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                'Like',
                widget.onLike,
                color: widget.liked ? const Color(0xFFE5487F) : null,
                bounce: widget.liked,
              ),
              action(Icons.chat_bubble_outline_rounded, 'Comment', widget.onComment,
                  color: widget.open ? kFeedPurple : null),
              action(Icons.ios_share_rounded, 'Share', widget.onShare),
              action(
                widget.saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                widget.saved ? 'Saved' : 'Save',
                widget.onSave,
                color: widget.saved ? kFeedPurple : null,
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: widget.open
                ? Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 10),
                    child: Column(
                      children: [
                        for (final c in widget.comments)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _Mono(name: c.author, tint: kFeedPurple, size: 30),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF6F2FF),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${c.author} · ${c.time}',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _ink),
                                        ),
                                        Text(c.text, style: const TextStyle(fontSize: 13.5, color: _ink)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _draft,
                                onSubmitted: (_) => _send(),
                                decoration: InputDecoration(
                                  hintText: 'Write a comment',
                                  isDense: true,
                                  filled: true,
                                  fillColor: const Color(0xFFF6F2FF),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(99),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              tooltip: 'Send comment',
                              onPressed: _send,
                              style: IconButton.styleFrom(backgroundColor: kFeedPurple),
                              icon: const Icon(Icons.send_rounded, size: 18, color: Colors.white),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
