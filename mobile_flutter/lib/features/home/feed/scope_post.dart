import 'package:flutter/material.dart';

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

enum PostSize { small, medium, large }

extension PostSizeX on PostSize {
  double get fontSize => switch (this) {
    PostSize.small => 18,
    PostSize.medium => 23,
    PostSize.large => 30,
  };

  String get label => switch (this) {
    PostSize.small => 'S',
    PostSize.medium => 'M',
    PostSize.large => 'L',
  };
}

PostSize postSizeFromWire(String? s) => PostSize.values.firstWhere(
  (z) => z.label == s,
  orElse: () => PostSize.medium,
);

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

  /// Highlighter colour and the text colour used on top of it.
  final Color mark;
  final Color markInk;
  final bool dark;
}

/// The first theme is the Uniscope signature one (brand teal) and the default.
/// The backend accepts theme indexes 0..6, so keep this list at 7 entries.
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
    [Color(0xFFFFE9D6), Color(0xFFFFC9A3)],
    Color(0xFF3B1F10),
    Color(0xFFFFF3A8),
    Color(0xFF3B1F10),
  ),
  ScopeTheme(
    'Mint',
    [Color(0xFFE2F5EC), Color(0xFFB5E4CF)],
    Color(0xFF0F3D2B),
    Color(0xFFFFE08A),
    Color(0xFF0F3D2B),
  ),
  ScopeTheme(
    'Lilac',
    [Color(0xFFEEE8FF), Color(0xFFCDBEFF)],
    Color(0xFF2A1F5E),
    Color(0xFFFFD1E1),
    Color(0xFF2A1F5E),
  ),
  ScopeTheme(
    'Paper',
    [Color(0xFFFFFBF0), Color(0xFFF3EAD2)],
    Color(0xFF3A3322),
    Color(0xFFB5E4CF),
    Color(0xFF0F3D2B),
  ),
  ScopeTheme(
    'Rose',
    [Color(0xFFFFE3EE), Color(0xFFFFBFD6)],
    Color(0xFF5A1634),
    Color(0xFFFFF0A8),
    Color(0xFF5A1634),
  ),
];

extension PostTypeTheme on PostType {
  /// The theme a post of this kind starts with (an index into [kScopeThemes]).
  /// Scope, the signature teal, belongs to Ask.
  int get defaultTheme => switch (this) {
    PostType.ask => 0, // Scope
    PostType.insight => 5, // Paper
    PostType.tip => 2, // Sunrise
    PostType.story => 4, // Lilac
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
    this.size = PostSize.medium,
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
  final PostSize size;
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

  ScopeTheme get scopeTheme =>
      kScopeThemes[effectiveTheme(type, theme) % kScopeThemes.length];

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
    size: postSizeFromWire(j['size'] as String?),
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

/// Turns post text into spans. `*word*` becomes highlighted. While editing
/// ([showMarks]) the stars stay visible but faded so the cursor still lines up.
List<InlineSpan> scopeSpans(
  String text,
  TextStyle base,
  ScopeTheme theme, {
  bool showMarks = false,
}) {
  final spans = <InlineSpan>[];
  var i = 0;
  final star = base.copyWith(color: base.color?.withValues(alpha: 0.35));
  final hot = base.copyWith(color: theme.markInk, backgroundColor: theme.mark);
  for (final m in _markRe.allMatches(text)) {
    if (m.start > i)
      spans.add(TextSpan(text: text.substring(i, m.start), style: base));
    if (showMarks) spans.add(TextSpan(text: '*', style: star));
    spans.add(TextSpan(text: m.group(1), style: hot));
    if (showMarks) spans.add(TextSpan(text: '*', style: star));
    i = m.end;
  }
  if (i < text.length)
    spans.add(TextSpan(text: text.substring(i), style: base));
  return spans;
}

/// Characters that count toward the limit (stars are formatting, not text).
int visibleLength(String text) => text.replaceAll('*', '').length;

/// Post text without the highlight stars (for sharing as plain text).
String plainPostText(String text) => text.replaceAll('*', '');

const kMaxPostChars = 280;
const kMaxCommentChars = 500;
