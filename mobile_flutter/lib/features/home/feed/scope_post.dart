import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'rich_text.dart';

/// "Scope posts" (UNI-41): short, text-only posts on the Home feed, shown as
/// styled cards. Written by aspirants and mentors, stored by the backend
/// (/community), checked for abusive words before they are saved.

/// What kind of post it is. Shown as a small chip on the card.
enum PostType { insight, ask, tip, story, poll }

extension PostTypeX on PostType {
  String get label => switch (this) {
    PostType.insight => 'Insight',
    PostType.ask => 'Ask',
    PostType.tip => 'Tip',
    PostType.story => 'Story',
    PostType.poll => 'Poll',
  };

  String get wire => name.toUpperCase();

  IconData get icon => switch (this) {
    PostType.insight => Icons.lightbulb_rounded,
    PostType.ask => Icons.help_rounded,
    PostType.tip => Icons.bolt_rounded,
    PostType.story => Icons.auto_stories_rounded,
    PostType.poll => Icons.poll_rounded,
  };

  String get hint => switch (this) {
    PostType.insight =>
      'Share something you learned about a college or course...',
    PostType.ask => 'What do you want to ask the community?',
    PostType.tip => 'Give a short tip that would have helped you earlier...',
    PostType.story => 'Tell your journey in a few lines...',
    PostType.poll => 'Ask a question people can vote on...',
  };
}

/// Polls: 2 to 4 options of up to 40 characters, open for 1, 3 or 7 days.
const kPollMinOptions = 2;
const kPollMaxOptions = 4;
const kPollOptionMaxChars = 40;
const kPollDays = [1, 3, 7];
const kPollDefaultDays = 7;

class PollOption {
  const PollOption({required this.id, required this.text, required this.votes});
  final String id;
  final String text;
  final int votes;

  factory PollOption.fromJson(Map<String, dynamic> j) => PollOption(
    id: j['id'] as String,
    text: j['text'] as String? ?? '',
    votes: (j['votes'] as num?)?.toInt() ?? 0,
  );
}

/// The poll on a POLL post: options with their vote counts, which one the
/// viewer picked, and when voting closes. Votes are anonymous.
class ScopePoll {
  const ScopePoll({
    required this.options,
    required this.totalVotes,
    required this.endsAt,
    required this.closed,
    this.myVote,
  });

  final List<PollOption> options;
  final int totalVotes;
  final String? myVote;
  final DateTime endsAt;
  final bool closed;

  bool get voted => myVote != null;

  factory ScopePoll.fromJson(Map<String, dynamic> j) => ScopePoll(
    options: (j['options'] as List)
        .map((o) => PollOption.fromJson(o as Map<String, dynamic>))
        .toList(),
    totalVotes: (j['totalVotes'] as num?)?.toInt() ?? 0,
    myVote: j['myVote'] as String?,
    endsAt: DateTime.parse(j['endsAt'] as String).toLocal(),
    closed: j['closed'] as bool? ?? false,
  );

  /// This poll with the viewer's vote moved to [optionId] (shown at once while
  /// the server confirms).
  ScopePoll withVote(String optionId) {
    if (myVote == optionId) return this;
    return ScopePoll(
      options: [
        for (final o in options)
          PollOption(
            id: o.id,
            text: o.text,
            votes:
                o.votes + (o.id == optionId ? 1 : 0) - (o.id == myVote ? 1 : 0),
          ),
      ],
      totalVotes: totalVotes + (myVote == null ? 1 : 0),
      myVote: optionId,
      endsAt: endsAt,
      closed: closed,
    );
  }

  /// "3 days left", "5h left", "Ended".
  String get timeLeft {
    if (closed) return 'Ended';
    final d = endsAt.difference(DateTime.now());
    // Rounded, so a poll set for 3 days reads "3d left" and not "2d left".
    if (d.inHours >= 36) return '${(d.inHours / 24).round()}d left';
    if (d.inHours >= 1) return '${d.inHours}h left';
    final m = d.inMinutes < 1 ? 1 : d.inMinutes;
    return '${m}m left';
  }
}

PostType postTypeFromWire(String? s) => PostType.values.firstWhere(
  (t) => t.wire == s,
  orElse: () => PostType.insight,
);

/// Reactions. Deliberately not a plain "like": each one says why the post
/// mattered, and each has its own Uniscope icon (see reaction_badge.dart).
/// Tapping reacts with Spark (the default); pressing and holding opens the
/// row of [kPickerReactions] to choose another.
///
/// Stored on the server as: helpful = HELPFUL, insightful = INSIGHTFUL,
/// guided = GUIDED, celebrate = CELEBRATE (shown as "Got in"), support =
/// SUPPORT, sameHere = SAME_HERE, loved = LOVED, honest = HONEST.
/// [inspiring] is an older reaction that is no longer offered; existing ones
/// still count and show as a Spark.
enum Reaction {
  helpful,
  insightful,
  guided,
  celebrate,
  support,
  sameHere,
  loved,
  honest,
  inspiring,
}

/// The reactions offered in the picker, in order.
const kPickerReactions = [
  Reaction.helpful,
  Reaction.insightful,
  Reaction.guided,
  Reaction.celebrate,
  Reaction.support,
  Reaction.sameHere,
  Reaction.loved,
  Reaction.honest,
];

extension ReactionX on Reaction {
  String get label => switch (this) {
    Reaction.helpful || Reaction.inspiring => 'Spark',
    Reaction.insightful => 'Clear view',
    Reaction.guided => 'Guided me',
    Reaction.celebrate => 'Got in',
    Reaction.support => 'Backed',
    Reaction.sameHere => 'Been there',
    Reaction.loved => 'Loved it',
    Reaction.honest => 'Honest take',
  };

  String get wire => switch (this) {
    Reaction.helpful => 'HELPFUL',
    Reaction.insightful => 'INSIGHTFUL',
    Reaction.guided => 'GUIDED',
    Reaction.celebrate => 'CELEBRATE',
    Reaction.support => 'SUPPORT',
    Reaction.sameHere => 'SAME_HERE',
    Reaction.loved => 'LOVED',
    Reaction.honest => 'HONEST',
    Reaction.inspiring => 'INSPIRING',
  };

  /// The icon's drawing colour, and the soft colour behind it. Taken from the
  /// brand palette ramps (amber, teal, blue, purple, pink, gray, coral, green).
  Color get color => switch (this) {
    Reaction.helpful || Reaction.inspiring => const Color(0xFFBA7517),
    Reaction.insightful => const Color(0xFF0F6E56),
    Reaction.guided => const Color(0xFF185FA5),
    Reaction.celebrate => const Color(0xFF534AB7),
    Reaction.support => const Color(0xFF993556),
    Reaction.sameHere => const Color(0xFF5F5E5A),
    Reaction.loved => const Color(0xFF993C1D),
    Reaction.honest => const Color(0xFF3B6D11),
  };

  Color get tint => switch (this) {
    Reaction.helpful || Reaction.inspiring => const Color(0xFFFAEEDA),
    Reaction.insightful => const Color(0xFFE1F5EE),
    Reaction.guided => const Color(0xFFE6F1FB),
    Reaction.celebrate => const Color(0xFFEEEDFE),
    Reaction.support => const Color(0xFFFBEAF0),
    Reaction.sameHere => const Color(0xFFF1EFE8),
    Reaction.loved => const Color(0xFFFAECE7),
    Reaction.honest => const Color(0xFFEAF3DE),
  };

  /// What the button, the stacked summary and the lists show: an older
  /// Inspiring counts as Spark.
  Reaction get shown => this == Reaction.inspiring ? Reaction.helpful : this;
}

Reaction? reactionFromWire(String? s) {
  for (final r in Reaction.values) {
    if (r.wire == s) return r;
  }
  return null;
}

Map<Reaction, int> reactionCountsFromJson(Object? json) {
  final m = json is Map ? json : const {};
  return {
    for (final r in Reaction.values) r: (m[r.wire] as num?)?.toInt() ?? 0,
  };
}

/// One person's reaction to a post, as listed when the icon summary is opened.
class ReactionPerson {
  const ReactionPerson({
    required this.user,
    required this.reaction,
    this.mine = false,
  });

  final CommunityAuthor user;
  final Reaction reaction;
  final bool mine;
}

/// A card theme: the background colours of the post plus its text colours.
class ScopeTheme {
  const ScopeTheme(
    this.name,
    this.colors,
    this.ink,
    this.mark,
    this.markInk, {
    this.dark = false,
  });

  final String name;
  final List<Color> colors;

  /// Text colour.
  final Color ink;

  /// The same theme with the author's own text colour.
  ScopeTheme withInk(Color c) =>
      ScopeTheme(name, colors, c, mark, markInk, dark: dark);

  /// Highlighter colour and the text colour used on top of it.
  final Color mark;
  final Color markInk;
  final bool dark;
}

/// The card colours come from the Uniscope logo: its teal and navy, the warm
/// orange of the mark, plus plain black and white. The first one is the
/// Uniscope signature (brand teal) and the default. The saved number holds the
/// theme and the text colour together (see [packTheme]), and the backend
/// accepts up to [kThemePackBase] themes, so do not grow this past 10.
const kScopeThemes = <ScopeTheme>[
  ScopeTheme(
    'Scope',
    [Color(0xFF4C9E97), Color(0xFF2E6B78)],
    Colors.white,
    Color(0xFFFFE08A),
    Color(0xFF1A2B2A),
    dark: true,
  ),
  ScopeTheme(
    'Midnight',
    [Color(0xFF001A46), Color(0xFF22346B)],
    Colors.white,
    Color(0xFF6FD3C4),
    Color(0xFF001A46),
    dark: true,
  ),
  ScopeTheme(
    'Sunrise',
    [Color(0xFFFBD7B5), Color(0xFFF4A261)],
    Color(0xFF001A46),
    Color(0xFFE6F3F1),
    Color(0xFF001A46),
  ),
  ScopeTheme(
    'Mint',
    [Color(0xFFE6F3F1), Color(0xFFB5DAD6)],
    Color(0xFF0F3D38),
    Color(0xFFFFE08A),
    Color(0xFF0F3D38),
  ),
  ScopeTheme(
    'Lagoon',
    [Color(0xFF1F5A54), Color(0xFF0F3D38)],
    Colors.white,
    Color(0xFFF4A261),
    Color(0xFF001A46),
    dark: true,
  ),
  ScopeTheme(
    'Paper',
    [Color(0xFFF6F8F9), Color(0xFFE8ECEF)],
    Color(0xFF001A46),
    Color(0xFFB5DAD6),
    Color(0xFF0F3D38),
  ),
  ScopeTheme(
    'Ocean',
    [Color(0xFF2E6B78), Color(0xFF001A46)],
    Colors.white,
    Color(0xFF6FD3C4),
    Color(0xFF001A46),
    dark: true,
  ),
  ScopeTheme(
    'Black',
    [Color(0xFF0B0B0F), Color(0xFF1C1C22)],
    Colors.white,
    Color(0xFFF4A261),
    Color(0xFF0B0B0F),
    dark: true,
  ),
  ScopeTheme(
    'White',
    [Color(0xFFFFFFFF), Color(0xFFF1F4F5)],
    Color(0xFF0B0B0F),
    Color(0xFFE6F3F1),
    Color(0xFF0B0B0F),
  ),
];

/// A text colour the author can pick; [color] null means "the theme's own".
class InkChoice {
  const InkChoice(this.name, this.color);
  final String name;
  final Color? color;
}

const kInkChoices = <InkChoice>[
  InkChoice('Auto', null),
  InkChoice('White', Color(0xFFFFFFFF)),
  InkChoice('Black', Color(0xFF1A1A1A)),
  InkChoice('Teal', Color(0xFF0F6E56)),
  InkChoice('Navy', Color(0xFF001A46)),
  InkChoice('Coral', Color(0xFFC2573B)),
  InkChoice('Gold', Color(0xFFB7791F)),
  InkChoice('Pink', Color(0xFFC2185B)),
];

/// The text colour rides inside the saved theme number, so no new field is
/// needed: theme + (number of themes x colour index). An older app still reads
/// the theme part and ignores the colour.
/// Room for this many card themes in the saved number (the backend limit).
const kThemePackBase = 10;

/// The card font rides in the same number, above the colour: theme + 10 x colour
/// + 80 x font (an older app reads the theme and colour parts and ignores it).
const kFontPackBase = kThemePackBase * 8;
int packTheme(int theme, int ink, [int font = 0]) =>
    theme + kThemePackBase * ink + kFontPackBase * font;
int themeOf(int packed) => packed % kThemePackBase;
int inkOf(int packed) => (packed % kFontPackBase) ~/ kThemePackBase;
int fontOf(int packed) =>
    (packed ~/ kFontPackBase).clamp(0, PostFont.values.length - 1);

extension PostTypeTheme on PostType {
  /// The theme a post of this kind starts with (an index into [kScopeThemes]).
  /// Scope, the signature teal, belongs to Ask.
  int get defaultTheme => switch (this) {
    PostType.ask => 0, // Scope
    PostType.insight => 5, // Paper
    PostType.tip => 2, // Sunrise
    PostType.story => 4, // Lagoon
    PostType.poll => 1, // Midnight
  };
}

/// The theme a post is drawn with. Index 0 was the old default for every kind,
/// so for anything but Ask it means "no choice made" and the kind's own colour
/// is used. Every other index is the author's pick and is kept as is.
int effectiveTheme(PostType type, int stored) =>
    (stored == 0 && type != PostType.ask) ? type.defaultTheme : stored;

/// Who wrote a post or comment.
class CommunityAuthor {
  const CommunityAuthor({
    required this.id,
    required this.displayName,
    required this.role,
    required this.detail,
    this.avatarUrl,
    this.isVerified = false,
  });

  final String id;
  final String displayName;

  /// "MENTOR", "ASPIRANT" or "ADMIN".
  final String role;

  /// A mentor's college or an aspirant's stream.
  final String detail;
  final String? avatarUrl;
  final bool isVerified;

  bool get isMentor => role == 'MENTOR';

  String get roleLabel => switch (role) {
    'MENTOR' => 'Mentor',
    'ASPIRANT' => 'Aspirant',
    _ => 'Uniscope',
  };

  factory CommunityAuthor.fromJson(Map<String, dynamic> j) => CommunityAuthor(
    id: j['id'] as String,
    displayName: j['displayName'] as String? ?? 'Member',
    role: j['role'] as String? ?? 'ASPIRANT',
    detail: j['detail'] as String? ?? '',
    avatarUrl: j['avatarUrl'] as String?,
    isVerified: j['isVerified'] as bool? ?? false,
  );
}

class ScopePost {
  const ScopePost({
    required this.id,
    required this.type,
    required this.text,
    required this.createdAt,
    required this.author,
    this.editedAt,
    this.theme = 0,
    this.align = TextAlign.left,
    this.size = kDefaultSizeLevel,
    this.bold = true,
    this.counts = const {},
    this.commentCount = 0,
    this.myReaction,
    this.saved = false,
    this.mine = false,
    this.poll,
  });

  final String id;
  final PostType type;

  /// The post text. Words wrapped in *stars* are highlighted.
  final String text;
  final DateTime createdAt;
  final DateTime? editedAt;
  final CommunityAuthor author;
  final int theme;
  final TextAlign align;

  /// The size level of the whole text, 0 to 9 (see [sizePx]).
  final int size;
  final bool bold;
  final Map<Reaction, int> counts;
  final int commentCount;
  final Reaction? myReaction;
  final bool saved;
  final bool mine;

  /// Set on poll posts.
  final ScopePoll? poll;

  int count(Reaction r) => counts[r] ?? 0;

  /// Every reaction on the post, whichever kind.
  int get totalReactions => counts.values.fold(0, (sum, n) => sum + n);

  /// The kinds of reaction people used, most used first (at most [max]).
  /// An older Inspiring counts as Spark.
  List<Reaction> topReactions([int max = 3]) {
    final byKind = <Reaction, int>{};
    counts.forEach((r, n) {
      if (n > 0) byKind[r.shown] = (byKind[r.shown] ?? 0) + n;
    });
    final kinds = byKind.keys.toList()
      ..sort((a, b) => byKind[b]!.compareTo(byKind[a]!));
    return kinds.take(max).toList();
  }

  ScopeTheme get scopeTheme {
    final base = kScopeThemes[effectiveTheme(type, themeOf(theme))];
    final i = inkOf(theme);
    final c = i > 0 && i < kInkChoices.length ? kInkChoices[i].color : null;
    return c == null ? base : base.withInk(c);
  }

  factory ScopePost.fromJson(Map<String, dynamic> j) => ScopePost(
    id: j['id'] as String,
    type: postTypeFromWire(j['type'] as String?),
    text: j['text'] as String? ?? '',
    createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
    editedAt: j['editedAt'] == null
        ? null
        : DateTime.parse(j['editedAt'] as String).toLocal(),
    author: CommunityAuthor.fromJson(j['author'] as Map<String, dynamic>),
    theme: (j['theme'] as num?)?.toInt() ?? 0,
    align: j['align'] == 'center' ? TextAlign.center : TextAlign.left,
    size: sizeLevelFromWire(j['size'] as String?),
    bold: j['bold'] as bool? ?? true,
    counts: reactionCountsFromJson(j['counts']),
    commentCount: (j['commentCount'] as num?)?.toInt() ?? 0,
    myReaction: reactionFromWire(j['myReaction'] as String?),
    saved: j['saved'] as bool? ?? false,
    mine: j['mine'] as bool? ?? false,
    poll: j['poll'] is Map<String, dynamic>
        ? ScopePoll.fromJson(j['poll'] as Map<String, dynamic>)
        : null,
  );

  ScopePost copyWith({
    Map<Reaction, int>? counts,
    Reaction? myReaction,
    bool clearReaction = false,
    bool? saved,
    int? commentCount,
    ScopePoll? poll,
  }) => ScopePost(
    id: id,
    type: type,
    text: text,
    createdAt: createdAt,
    editedAt: editedAt,
    author: author,
    theme: theme,
    align: align,
    size: size,
    bold: bold,
    counts: counts ?? this.counts,
    commentCount: commentCount ?? this.commentCount,
    myReaction: clearReaction ? null : (myReaction ?? this.myReaction),
    saved: saved ?? this.saved,
    mine: mine,
    poll: poll ?? this.poll,
  );
}

class ScopeComment {
  ScopeComment({
    required this.id,
    required this.postId,
    required this.text,
    required this.createdAt,
    required this.author,
    this.parentId,
    this.mine = false,
    this.canDelete = false,
    this.isAnswer = false,
    List<ScopeComment>? replies,
  }) : replies = replies ?? [];

  final String id;
  final String postId;

  /// Set on a reply: the top-level comment it sits under.
  final String? parentId;
  final String text;
  final DateTime createdAt;
  final CommunityAuthor author;
  final bool mine;
  final bool canDelete;

  /// A mentor's top-level comment on an Ask post, shown first with a badge.
  final bool isAnswer;

  /// Replies, oldest first (empty on a reply: replies are one level deep).
  final List<ScopeComment> replies;

  bool get isReply => parentId != null;

  /// This comment and everything under it.
  int get totalCount => 1 + replies.length;

  factory ScopeComment.fromJson(Map<String, dynamic> j) => ScopeComment(
    id: j['id'] as String,
    postId: j['postId'] as String,
    parentId: j['parentId'] as String?,
    text: j['text'] as String? ?? '',
    createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
    author: CommunityAuthor.fromJson(j['author'] as Map<String, dynamic>),
    mine: j['mine'] as bool? ?? false,
    canDelete: j['canDelete'] as bool? ?? false,
    isAnswer: j['isAnswer'] as bool? ?? false,
    replies: [
      for (final r in (j['replies'] as List? ?? const []))
        ScopeComment.fromJson(r as Map<String, dynamic>),
    ],
  );
}

/// A recent mentor answer worth reading (shown to aspirants on Home).
class AnswerForYou {
  const AnswerForYou({
    required this.postId,
    required this.question,
    required this.answer,
    required this.mentor,
  });

  final String postId;
  final String question;
  final String answer;
  final CommunityAuthor mentor;

  factory AnswerForYou.fromJson(Map<String, dynamic> j) => AnswerForYou(
    postId: j['postId'] as String,
    question: j['question'] as String? ?? '',
    answer: j['answer'] as String? ?? '',
    mentor: CommunityAuthor.fromJson(j['mentor'] as Map<String, dynamic>),
  );
}

/// A mentor who has been answering lately, and how many answers.
class MentorToMeet {
  const MentorToMeet({required this.mentor, required this.answers});
  final CommunityAuthor mentor;
  final int answers;

  factory MentorToMeet.fromJson(Map<String, dynamic> j) => MentorToMeet(
    mentor: CommunityAuthor.fromJson(j['mentor'] as Map<String, dynamic>),
    answers: (j['answers'] as num?)?.toInt() ?? 0,
  );
}

/// Ask posts no mentor has answered yet (shown to mentors on Home).
class WaitingQuestions {
  const WaitingQuestions({required this.count, required this.sample});
  final int count;
  final List<({String id, String text})> sample;

  factory WaitingQuestions.fromJson(Map<String, dynamic> j) => WaitingQuestions(
    count: (j['count'] as num?)?.toInt() ?? 0,
    sample: [
      for (final s in (j['sample'] as List? ?? const []))
        (
          id: (s as Map<String, dynamic>)['id'] as String,
          text: s['text'] as String? ?? '',
        ),
    ],
  );
}

/// What Home shows besides the feed: the question of the day for everyone, and
/// by role either an answer and a mentor to meet (aspirants) or the questions
/// waiting for an answer (mentors).
class HomeHighlights {
  const HomeHighlights({
    required this.question,
    this.answerForYou,
    this.mentorToMeet,
    this.waiting,
  });

  final String question;
  final AnswerForYou? answerForYou;
  final MentorToMeet? mentorToMeet;
  final WaitingQuestions? waiting;

  factory HomeHighlights.fromJson(Map<String, dynamic> j) => HomeHighlights(
    question:
        (j['questionOfDay'] as Map<String, dynamic>?)?['text'] as String? ?? '',
    answerForYou: j['answerForYou'] is Map<String, dynamic>
        ? AnswerForYou.fromJson(j['answerForYou'] as Map<String, dynamic>)
        : null,
    mentorToMeet: j['mentorToMeet'] is Map<String, dynamic>
        ? MentorToMeet.fromJson(j['mentorToMeet'] as Map<String, dynamic>)
        : null,
    waiting: j['waiting'] is Map<String, dynamic>
        ? WaitingQuestions.fromJson(j['waiting'] as Map<String, dynamic>)
        : null,
  );
}

String timeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  if (d.inDays < 7) return '${d.inDays}d';
  return '${(d.inDays / 7).floor()}w';
}

final _markRe = RegExp(r'\*([^*\n]+)\*');

/// Turns post text into spans: *word* is highlighted, and a run of words
/// saved with a size or bold (see rich_text.dart) is drawn that way. While
/// editing ([showMarks]) every character stays in the spans, so the cursor
/// still lines up: the stars show faded and the size and bold characters take
/// no room.
///
/// [sizeOf] turns a size level into a font size; posts use [sizePx], a story
/// card scales it to its own size.
List<InlineSpan> scopeSpans(
  String text,
  TextStyle base,
  ScopeTheme theme, {
  bool showMarks = false,
  double Function(int level)? sizeOf,
}) {
  final px = sizeOf ?? sizePx;
  // A post card keeps a sensible height: when big letters and many of them
  // would make a wall of text, every size is scaled down by the same amount.
  // (A story card fits its own text instead, so it passes [sizeOf].)
  final fit = sizeOf == null
      ? textFitFactor(text, base.fontSize ?? 23, px, kPostTextBudget)
      : 1.0;
  final star = List<bool>.filled(text.length, false);
  final hot = List<bool>.filled(text.length, false);
  for (final m in _markRe.allMatches(text)) {
    star[m.start] = true;
    star[m.end - 1] = true;
    for (var i = m.start + 1; i < m.end - 1; i++) {
      hot[i] = true;
    }
  }

  final spans = <InlineSpan>[];
  final run = StringBuffer();
  var cur = kPlainRun;
  var runKind = 0; // 0 words, 1 star
  var runHot = false;
  var runBold = false;
  int? runLevel;

  // Bold words are drawn a clear step heavier than the text around them.
  TextStyle weighted(TextStyle s, bool bold) =>
      bold ? s.copyWith(fontWeight: boldWeightOf(s.fontWeight)) : s;

  TextStyle sized(TextStyle s, int? l) {
    if (l == null && fit == 1.0) return s;
    final size = (l == null ? (base.fontSize ?? 23) : px(l)) * fit;
    return s.copyWith(fontSize: size);
  }

  void flush() {
    if (run.isEmpty) return;
    final t = run.toString();
    run.clear();
    if (runKind == 1) {
      if (showMarks) {
        final faded = base.copyWith(color: base.color?.withValues(alpha: 0.35));
        spans.add(
          TextSpan(text: t, style: sized(weighted(faded, runBold), runLevel)),
        );
      }
      return;
    }
    final style = runHot
        ? base.copyWith(color: theme.markInk, backgroundColor: theme.mark)
        : base;
    spans.add(
      TextSpan(text: t, style: sized(weighted(style, runBold), runLevel)),
    );
  }

  for (var i = 0; i < text.length; i++) {
    final u = text.codeUnitAt(i);
    if (isRichMarker(u)) {
      flush();
      cur = richRunOf(u);
      if (showMarks) {
        // Invisible, but still in the text so selections stay aligned.
        spans.add(
          TextSpan(
            text: text[i],
            style: base.copyWith(
              fontSize: 0.01,
              color: Colors.transparent,
              backgroundColor: Colors.transparent,
            ),
          ),
        );
      }
      continue;
    }
    final kind = star[i] ? 1 : 0;
    final isHot = hot[i];
    if (run.isNotEmpty &&
        (kind != runKind ||
            isHot != runHot ||
            cur.level != runLevel ||
            cur.bold != runBold)) {
      flush();
    }
    if (run.isEmpty) {
      runKind = kind;
      runHot = isHot;
      runLevel = cur.level;
      runBold = cur.bold;
    }
    run.write(text[i]);
  }
  flush();
  return spans;
}

/// How much to scale every size so the text stays within about [budget]
/// (letters x size squared, which tracks the area it fills). 1 for any text
/// that fits; for a post that includes a full 280 characters at the default
/// size, so ordinary posts are never touched.
double textFitFactor(
  String text,
  double baseSize,
  double Function(int) px,
  double budget,
) {
  var weight = 0.0;
  int? level;
  for (var i = 0; i < text.length; i++) {
    final u = text.codeUnitAt(i);
    if (isRichMarker(u)) {
      level = richRunOf(u).level;
    } else if (u != 0x2A) {
      final size = level == null ? baseSize : px(level);
      weight += size * size;
    }
  }
  if (weight <= budget) return 1.0;
  return math.sqrt(budget / weight);
}

/// Characters that count toward the limit (the stars and the size and bold
/// characters are formatting, not text).
int visibleLength(String text) => richVisibleLength(text);

/// Post text without the formatting (for sharing as plain text).
String plainPostText(String text) => stripRichMarkers(text).replaceAll('*', '');

/// See [textFitFactor]. 280 letters at the default size weigh 148,000.
const kPostTextBudget = 160000.0;

const kMaxPostChars = 280;
const kMaxCommentChars = 150;
