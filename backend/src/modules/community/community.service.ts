import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Injectable,
  Logger,
  NotFoundException,
  UnprocessableEntityException,
} from '@nestjs/common';
import {
  CommunityContentStatus,
  CommunityPostType,
  CommunityReaction,
  CommunityReportStatus,
  CommunityWordKind,
  NotificationType,
  Prisma,
  UserRole,
} from '@prisma/client';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import { AvatarService } from '../avatar/avatar.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { WordListService } from './moderation/word-list.service.js';
import { STORY_HOURS } from './story.constants.js';
import {
  CreateCommunityBanDto,
  CreateCommunityCommentDto,
  CreateCommunityPostDto,
  CreateCommunityReportDto,
  MAX_POST_CHARS,
  POLL_DEFAULT_DAYS,
  POLL_MAX_OPTIONS,
  POLL_MIN_OPTIONS,
  POLL_OPTION_MAX_CHARS,
  ResolveCommunityReportDto,
  UpdateCommunityPostDto,
} from './dto/community.dto.js';
import { BLOCKED_WORDS } from './moderation/blocked-words.js';
import { findContactInfo } from './moderation/contact-info.js';
import { visibleLength, withoutSizeMarks } from './moderation/rich-marks.js';
import { questionForDay } from './daily-questions.js';
import { mixByRole } from './feed-mix.js';

/** A post or comment reported by this many different people is hidden at
 * once, until an admin looks at it. */
export const AUTO_HIDE_REPORTERS = 10;

/** hiddenBy value for content hidden by the report threshold, not an admin. */
export const SYSTEM_HIDER = 'system';

/** Spark counts that earn the author a notification. */
export const SPARK_MILESTONES = [10, 25, 50, 100, 250, 500];

const DEFAULT_LIMIT = 20;
const MAX_LIMIT = 50;
const COMMENT_PAGE = 30;
const REACTION_PAGE = 30;
/** How many of the latest posts the Home feed ranks for each viewer. */
const FEED_WINDOW = 300;
/** How far back Home highlights look for answers and unanswered questions. */
const HIGHLIGHT_DAYS = 30;
const ADMIN_LIMIT = 50;
/** A story shows in the Home circles for this many hours, then it is gone. */

/** Per-user limits, counted over the last hour, so nobody can flood the feed. */
const POSTS_PER_HOUR = 10;
const COMMENTS_PER_HOUR = 30;
const REPORTS_PER_HOUR = 20;

/** Posts and comments by a banned account are not shown to anyone. They stay
 * in the database (and in the admin Community queue) and come back if the
 * account is unbanned. */
const AUTHOR_NOT_BANNED = { isBanned: false } as const;

const AUTHOR_SELECT = {
  id: true,
  displayName: true,
  role: true,
  verificationStatus: true,
  profile: {
    select: {
      avatarKey: true,
      updatedAt: true,
      stream: true,
      university: { select: { name: true } },
    },
  },
} satisfies Prisma.UserSelect;

type AuthorRow = Prisma.UserGetPayload<{ select: typeof AUTHOR_SELECT }>;

export interface CommunityAuthor {
  id: string;
  displayName: string;
  role: 'MENTOR' | 'ASPIRANT' | 'ADMIN';
  /** One line under the name: a mentor's college, an aspirant's stream. */
  detail: string;
  avatarUrl: string | null;
  isVerified: boolean;
}

export interface CommunityPollResponse {
  options: { id: string; text: string; votes: number }[];
  totalVotes: number;
  /** The option the viewer voted for, if any. */
  myVote: string | null;
  endsAt: string;
  closed: boolean;
}

export interface CommunityPostResponse {
  id: string;
  type: CommunityPostType;
  text: string;
  theme: number;
  align: string;
  size: string;
  bold: boolean;
  createdAt: string;
  editedAt: string | null;
  author: CommunityAuthor;
  counts: Record<CommunityReaction, number>;
  commentCount: number;
  myReaction: CommunityReaction | null;
  saved: boolean;
  mine: boolean;
  /** Set on POLL posts. */
  poll: CommunityPollResponse | null;
}

export interface CommunityCommentResponse {
  id: string;
  postId: string;
  /** Set on a reply: the top-level comment it sits under. */
  parentId: string | null;
  text: string;
  createdAt: string;
  author: CommunityAuthor;
  mine: boolean;
  /** The viewer may delete it: their own comment, or any comment on their post. */
  canDelete: boolean;
  /** A mentor's top-level comment on an Ask post: shown first, as an answer. */
  isAnswer: boolean;
  /** Replies to a top-level comment, oldest first (empty on replies). */
  replies: CommunityCommentResponse[];
}

const emptyCounts = (): Record<CommunityReaction, number> => ({
  HELPFUL: 0,
  SAME_HERE: 0,
  INSPIRING: 0,
  INSIGHTFUL: 0,
  SUPPORT: 0,
  CELEBRATE: 0,
  GUIDED: 0,
  LOVED: 0,
  HONEST: 0,
});

/** The start of a post or comment, for a notification line. */
const snippet = (text: string, max = 60) => {
  const plain = withoutSizeMarks(text).replace(/\*/g, '').replace(/\s+/g, ' ').trim();
  return plain.length > max ? `${plain.slice(0, max - 1).trimEnd()}…` : plain;
};

/**
 * The Home community feed (UNI-41): text-only posts by aspirants and mentors,
 * with reactions, saves, comments and reports. Every post and comment passes
 * the blocked-words check before it is saved; anything that slips through is
 * reported and handled by an admin from the panel's Community page.
 */
@Injectable()
export class CommunityService {
  private readonly logger = new Logger(CommunityService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly avatars: AvatarService,
    private readonly wordList: WordListService,
    private readonly notifications: NotificationsService,
  ) {}

  /** Sends an in-app + push notification; a failure never breaks the action
   * that triggered it. */
  private notify(
    userId: string,
    title: string,
    body: string,
    metadata: Record<string, string>,
  ): void {
    this.notifications
      .send({
        userId,
        type: NotificationType.SYSTEM,
        title,
        body,
        metadata: { kind: 'community', ...metadata },
      })
      .catch((e) => this.logger.warn(`community notification failed: ${e}`));
  }

  /** Whether either of two people has blocked the other. */
  private async blockedBetween(a: string, b: string): Promise<boolean> {
    const row = await this.prisma.blockedUser.findFirst({
      where: {
        OR: [
          { blockerId: a, blockedId: b },
          { blockerId: b, blockedId: a },
        ],
      },
      select: { blockerId: true },
    });
    return !!row;
  }

  // ── Shared helpers ─────────────────────────────────────────────────────

  private toAuthor(u: AuthorRow): CommunityAuthor {
    const p = u.profile;
    const role = u.role as CommunityAuthor['role'];
    const detail =
      role === UserRole.MENTOR
        ? (p?.university?.name ?? p?.stream ?? 'Mentor')
        : role === UserRole.ASPIRANT
          ? p?.stream
            ? `${p.stream} aspirant`
            : 'Aspirant'
          : 'Uniscope';
    return {
      id: u.id,
      displayName: u.displayName,
      role,
      detail,
      avatarUrl: p ? this.avatars.publicUrl(u.id, p.avatarKey, p.updatedAt) : null,
      isVerified: u.verificationStatus === 'VERIFIED',
    };
  }

  /** People the viewer blocked or who blocked the viewer: hidden both ways. */
  private async blockedIds(viewerId: string): Promise<string[]> {
    const rows = await this.prisma.blockedUser.findMany({
      where: { OR: [{ blockerId: viewerId }, { blockedId: viewerId }] },
      select: { blockerId: true, blockedId: true },
    });
    return rows.map((r) => (r.blockerId === viewerId ? r.blockedId : r.blockerId));
  }

  /** Rejects text with contact details. The 422 carries `reason: 'CONTACT'`
   * and the exact strings to remove in `blockedWords`, so the app can point at
   * them. Abusive words are NOT rejected: people are free to post, and the app
   * warns them strictly (permanent account restriction) before they do. */
  private rejectAbuse(text: string): void {
    const contacts = findContactInfo(text);
    if (contacts.length > 0) {
      throw new UnprocessableEntityException({
        statusCode: HttpStatus.UNPROCESSABLE_ENTITY,
        error: 'Unprocessable Entity',
        reason: 'CONTACT',
        message:
          "Please don't share phone numbers, links, emails or social handles here. Remove the highlighted details and try again.",
        blockedWords: contacts,
      });
    }
  }

  private async assertCanWrite(userId: string): Promise<void> {
    const ban = await this.prisma.communityBan.findUnique({ where: { userId } });
    if (ban) {
      throw new ForbiddenException(
        "You can't post or comment in the community right now. Contact support if you think this is a mistake.",
      );
    }
  }

  private async assertUnderLimit(
    kind: 'post' | 'comment' | 'report',
    userId: string,
  ): Promise<void> {
    const since = new Date(Date.now() - 60 * 60 * 1000);
    const [count, limit, label] =
      kind === 'post'
        ? [
            await this.prisma.communityPost.count({
              where: { authorId: userId, createdAt: { gte: since } },
            }),
            POSTS_PER_HOUR,
            'posts',
          ]
        : kind === 'comment'
          ? [
              await this.prisma.communityComment.count({
                where: { authorId: userId, createdAt: { gte: since } },
              }),
              COMMENTS_PER_HOUR,
              'comments',
            ]
          : [
              await this.prisma.communityReport.count({
                where: { reporterId: userId, createdAt: { gte: since } },
              }),
              REPORTS_PER_HOUR,
              'reports',
            ];
    if (count >= limit) {
      throw new HttpException(
        `You've reached the limit of ${limit} ${label} an hour. Please try again later.`,
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
  }

  private checkPostText(text: string): string {
    const trimmed = text.trim();
    const visible = visibleLength(trimmed);
    if (visible === 0) throw new BadRequestException('Write something first.');
    if (visible > MAX_POST_CHARS) {
      throw new BadRequestException(`Keep it under ${MAX_POST_CHARS} characters.`);
    }
    this.rejectAbuse(withoutSizeMarks(trimmed));
    return trimmed;
  }

  /** Builds post responses for a page, with counts and the viewer's state. */
  private async toPostResponses(
    rows: Prisma.CommunityPostGetPayload<{ include: { author: { select: typeof AUTHOR_SELECT } } }>[],
    viewerId: string,
  ): Promise<CommunityPostResponse[]> {
    if (rows.length === 0) return [];
    const ids = rows.map((r) => r.id);
    const [reactionCounts, commentCounts, mine, saves] = await Promise.all([
      this.prisma.communityPostReaction.groupBy({
        by: ['postId', 'reaction'],
        where: { postId: { in: ids } },
        _count: { _all: true },
      }),
      // Visible comments, and visible replies whose top-level comment is still
      // up (a reply under a removed comment is no longer shown).
      this.prisma.communityComment.groupBy({
        by: ['postId'],
        where: {
          postId: { in: ids },
          status: CommunityContentStatus.VISIBLE,
          author: AUTHOR_NOT_BANNED,
          OR: [{ parentId: null }, { parent: { status: CommunityContentStatus.VISIBLE } }],
        },
        _count: { _all: true },
      }),
      this.prisma.communityPostReaction.findMany({
        where: { postId: { in: ids }, userId: viewerId },
        select: { postId: true, reaction: true },
      }),
      this.prisma.communitySavedPost.findMany({
        where: { postId: { in: ids }, userId: viewerId },
        select: { postId: true },
      }),
    ]);

    const counts = new Map<string, Record<CommunityReaction, number>>();
    for (const r of reactionCounts) {
      const c = counts.get(r.postId) ?? emptyCounts();
      c[r.reaction] = r._count._all;
      counts.set(r.postId, c);
    }
    const comments = new Map(commentCounts.map((c) => [c.postId, c._count._all]));
    const myReaction = new Map(mine.map((m) => [m.postId, m.reaction]));
    const saved = new Set(saves.map((s) => s.postId));
    const polls = await this.loadPolls(rows, viewerId);

    return rows.map((r) => ({
      id: r.id,
      type: r.type,
      text: r.text,
      theme: r.theme,
      align: r.align,
      size: r.size,
      bold: r.bold,
      createdAt: r.createdAt.toISOString(),
      editedAt: r.editedAt?.toISOString() ?? null,
      author: this.toAuthor(r.author),
      counts: counts.get(r.id) ?? emptyCounts(),
      commentCount: comments.get(r.id) ?? 0,
      myReaction: myReaction.get(r.id) ?? null,
      saved: saved.has(r.id),
      mine: r.authorId === viewerId,
      poll: polls.get(r.id) ?? null,
    }));
  }

  /** Options, totals and the viewer's vote for the poll posts among [rows]. */
  private async loadPolls(
    rows: { id: string; type: CommunityPostType; pollEndsAt: Date | null; createdAt: Date }[],
    viewerId: string,
  ): Promise<Map<string, CommunityPollResponse>> {
    const out = new Map<string, CommunityPollResponse>();
    const pollRows = rows.filter((r) => r.type === CommunityPostType.POLL);
    if (pollRows.length === 0) return out;
    const ids = pollRows.map((r) => r.id);
    const [options, tallies, mine] = await Promise.all([
      this.prisma.communityPollOption.findMany({
        where: { postId: { in: ids } },
        orderBy: [{ postId: 'asc' }, { position: 'asc' }],
        select: { id: true, postId: true, text: true },
      }),
      this.prisma.communityPollVote.groupBy({
        by: ['optionId'],
        where: { postId: { in: ids } },
        _count: { _all: true },
      }),
      this.prisma.communityPollVote.findMany({
        where: { postId: { in: ids }, userId: viewerId },
        select: { postId: true, optionId: true },
      }),
    ]);
    const votesByOption = new Map(tallies.map((t) => [t.optionId, t._count._all]));
    const myVote = new Map(mine.map((m) => [m.postId, m.optionId]));
    const now = Date.now();
    for (const r of pollRows) {
      const opts = options
        .filter((o) => o.postId === r.id)
        .map((o) => ({ id: o.id, text: o.text, votes: votesByOption.get(o.id) ?? 0 }));
      const endsAt = r.pollEndsAt ?? r.createdAt;
      out.set(r.id, {
        options: opts,
        totalVotes: opts.reduce((n, o) => n + o.votes, 0),
        myVote: myVote.get(r.id) ?? null,
        endsAt: endsAt.toISOString(),
        closed: endsAt.getTime() <= now,
      });
    }
    return out;
  }

  /** Trims, checks and returns a poll's options (2 to 4, all different, clean). */
  private checkPollOptions(raw: string[] | undefined): string[] {
    const options = (raw ?? []).map((o) => o.replace(/\s+/g, ' ').trim());
    if (options.length < POLL_MIN_OPTIONS || options.length > POLL_MAX_OPTIONS) {
      throw new BadRequestException(
        `A poll needs ${POLL_MIN_OPTIONS} to ${POLL_MAX_OPTIONS} options.`,
      );
    }
    for (const o of options) {
      if (!o) throw new BadRequestException('Fill in every option, or remove the empty one.');
      if (o.length > POLL_OPTION_MAX_CHARS) {
        throw new BadRequestException(
          `Keep each option under ${POLL_OPTION_MAX_CHARS} characters.`,
        );
      }
    }
    if (new Set(options.map((o) => o.toLowerCase())).size !== options.length) {
      throw new BadRequestException('Each option must be different.');
    }
    for (const o of options) this.rejectAbuse(o);
    return options;
  }

  private async findVisiblePost(id: string) {
    const post = await this.prisma.communityPost.findFirst({
      where: { id, author: AUTHOR_NOT_BANNED },
    });
    if (!post || post.status !== CommunityContentStatus.VISIBLE) {
      throw new NotFoundException('This post is no longer available.');
    }
    return post;
  }

  // ── Feed ───────────────────────────────────────────────────────────────

  async me(userId: string): Promise<{ banned: boolean }> {
    const ban = await this.prisma.communityBan.findUnique({ where: { userId } });
    return { banned: !!ban };
  }

  async blockedWords(): Promise<{ words: readonly string[] }> {
    return { words: await this.wordList.words() };
  }

  /** One post, as the feed shows it (for a notification tap or a shared link). */
  async getPost(viewerId: string, id: string): Promise<CommunityPostResponse> {
    const row = await this.prisma.communityPost.findFirst({
      where: { id, author: AUTHOR_NOT_BANNED },
      include: { author: { select: AUTHOR_SELECT } },
    });
    if (
      !row ||
      row.status !== CommunityContentStatus.VISIBLE ||
      (row.authorId !== viewerId && (await this.blockedBetween(viewerId, row.authorId)))
    ) {
      throw new NotFoundException('This post is no longer available.');
    }
    const [res] = await this.toPostResponses([row], viewerId);
    return res;
  }

  /**
   * What Home shows besides the feed, depending on who is looking:
   * the question of the day for everyone; for an aspirant a recent mentor
   * answer ("answer for you") and a mentor worth meeting; for a mentor the
   * questions still waiting for an answer. Built from recent activity only,
   * never from who is "online".
   */
  async highlights(viewerId: string) {
    const me = await this.prisma.user.findUnique({
      where: { id: viewerId },
      select: { role: true, profile: { select: { stream: true } } },
    });
    const stream = me?.profile?.stream ?? null;
    const isMentor = me?.role === UserRole.MENTOR;
    const blocked = await this.blockedIds(viewerId);
    const since = new Date(Date.now() - HIGHLIGHT_DAYS * 24 * 60 * 60 * 1000);
    const q = questionForDay();

    // Recent mentor answers on Ask posts (top-level comments by mentors).
    const answers = await this.prisma.communityComment.findMany({
      where: {
        parentId: null,
        status: CommunityContentStatus.VISIBLE,
        createdAt: { gte: since },
        author: { role: UserRole.MENTOR, ...AUTHOR_NOT_BANNED },
        ...(blocked.length > 0 && { authorId: { notIn: blocked } }),
        post: {
          type: CommunityPostType.ASK,
          status: CommunityContentStatus.VISIBLE,
          author: AUTHOR_NOT_BANNED,
          ...(blocked.length > 0 && { authorId: { notIn: blocked } }),
        },
      },
      orderBy: { createdAt: 'desc' },
      take: 40,
      include: {
        author: { select: AUTHOR_SELECT },
        post: { select: { id: true, text: true } },
      },
    });
    const sameStream = (a: { author: AuthorRow }) =>
      !!stream && a.author.profile?.stream === stream;

    const bestAnswer = answers.find(sameStream) ?? answers[0];
    const answerForYou =
      bestAnswer && !isMentor
        ? {
            postId: bestAnswer.post.id,
            question: snippet(bestAnswer.post.text, 120),
            answer: snippet(bestAnswer.text, 170),
            mentor: this.toAuthor(bestAnswer.author),
          }
        : null;

    // The mentor who has answered the most lately (preferring the viewer's stream).
    const byMentor = new Map<string, { row: (typeof answers)[number]; n: number }>();
    for (const a of answers) {
      if (a.authorId === viewerId) continue;
      const cur = byMentor.get(a.authorId);
      byMentor.set(a.authorId, { row: cur?.row ?? a, n: (cur?.n ?? 0) + 1 });
    }
    const ranked = [...byMentor.values()].sort(
      (a, b) => Number(sameStream(b.row)) - Number(sameStream(a.row)) || b.n - a.n,
    );
    const top = ranked[0];
    const mentorToMeet =
      top && !isMentor
        ? { mentor: this.toAuthor(top.row.author), answers: top.n }
        : null;

    // For mentors: Ask posts nobody from the mentor side has answered yet.
    let waiting: { count: number; sample: { id: string; text: string }[] } | null = null;
    if (isMentor) {
      const where: Prisma.CommunityPostWhereInput = {
        type: CommunityPostType.ASK,
        status: CommunityContentStatus.VISIBLE,
        createdAt: { gte: since },
        authorId: { not: viewerId, ...(blocked.length > 0 && { notIn: blocked }) },
        author: AUTHOR_NOT_BANNED,
        NOT: {
          comments: {
            some: {
              status: CommunityContentStatus.VISIBLE,
              parentId: null,
              author: { role: UserRole.MENTOR, ...AUTHOR_NOT_BANNED },
            },
          },
        },
      };
      const [count, sample] = await Promise.all([
        this.prisma.communityPost.count({ where }),
        this.prisma.communityPost.findMany({
          where,
          orderBy: { createdAt: 'desc' },
          take: 3,
          select: { id: true, text: true },
        }),
      ]);
      waiting = { count, sample: sample.map((s) => ({ id: s.id, text: snippet(s.text, 110) })) };
    }

    return {
      questionOfDay: { text: q.text, day: q.day },
      answerForYou,
      mentorToMeet,
      waiting,
    };
  }

  async listPosts(
    viewerId: string,
    q: {
      type?: CommunityPostType;
      saved?: boolean;
      mine?: boolean;
      /** Posts by one mentor (their public profile). Students' posts are
       * never listed by author, so any other id returns an empty page. */
      authorId?: string;
      cursor?: string;
      limit?: number;
    },
  ): Promise<{ data: CommunityPostResponse[]; nextCursor: string | null }> {
    const take = Math.min(Math.max(q.limit ?? DEFAULT_LIMIT, 1), MAX_LIMIT);
    const blocked = await this.blockedIds(viewerId);
    if (q.authorId) {
      const author = await this.prisma.user.findFirst({
        where: { id: q.authorId, role: UserRole.MENTOR, ...AUTHOR_NOT_BANNED },
        select: { id: true },
      });
      if (!author || blocked.includes(q.authorId)) {
        return { data: [], nextCursor: null };
      }
    }
    // The Home feed (no filter) is ranked for the viewer; My posts, Saved and
    // a single type stay newest first.
    if (!q.mine && !q.saved && !q.type && !q.authorId) {
      return this.listForYou(viewerId, blocked, take, q.cursor);
    }
    const where: Prisma.CommunityPostWhereInput = {
      status: CommunityContentStatus.VISIBLE,
      author: AUTHOR_NOT_BANNED,
      // Stories are not feed posts: they only show in the Home circles, and
      // only for 24 hours. Everything else lists every other kind of post.
      ...(q.type === CommunityPostType.STORY
        ? { type: q.type, createdAt: { gte: new Date(Date.now() - STORY_HOURS * 3_600_000) } }
        : { type: q.type ?? { not: CommunityPostType.STORY } }),
      ...(q.mine && { authorId: viewerId }),
      ...(!q.mine && q.authorId && { authorId: q.authorId }),
      ...(!q.mine && !q.authorId && blocked.length > 0 && { authorId: { notIn: blocked } }),
      ...(q.saved && { saves: { some: { userId: viewerId } } }),
    };
    const rows = await this.prisma.communityPost.findMany({
      where,
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: take + 1,
      include: { author: { select: AUTHOR_SELECT } },
      ...(q.cursor && { cursor: { id: q.cursor }, skip: 1 }),
    });
    const hasMore = rows.length > take;
    const page = hasMore ? rows.slice(0, take) : rows;
    return {
      data: await this.toPostResponses(page, viewerId),
      nextCursor: hasMore ? page[page.length - 1].id : null,
    };
  }

  /**
   * The Home feed, ranked for the viewer. Newer posts rank higher (a post's
   * pull halves every 36 hours), and posts from the viewer's own stream get a
   * lift, so a medical aspirant sees medical posts first without older posts
   * disappearing. Mentors get no extra lift, and students' and mentors' posts
   * then take turns so neither side fills the feed. Ranks the latest
   * FEED_WINDOW posts; [cursor] is how many were already shown.
   */
  private async listForYou(
    viewerId: string,
    blocked: string[],
    take: number,
    cursor?: string,
  ): Promise<{ data: CommunityPostResponse[]; nextCursor: string | null }> {
    const [me, rows] = await Promise.all([
      this.prisma.user.findUnique({
        where: { id: viewerId },
        select: { profile: { select: { stream: true } } },
      }),
      this.prisma.communityPost.findMany({
        where: {
          status: CommunityContentStatus.VISIBLE,
          author: AUTHOR_NOT_BANNED,
          type: { not: CommunityPostType.STORY },
          ...(blocked.length > 0 && { authorId: { notIn: blocked } }),
        },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: FEED_WINDOW,
        include: { author: { select: AUTHOR_SELECT } },
      }),
    ]);
    const stream = me?.profile?.stream ?? null;
    const now = Date.now();
    const ranked = rows
      .map((r) => {
        const ageHours = Math.max(now - r.createdAt.getTime(), 0) / 3_600_000;
        let score = 0.5 ** (ageHours / 36);
        if (stream && r.author.profile?.stream === stream) score += 0.35;
        return { r, score };
      })
      .sort((a, b) => b.score - a.score || b.r.createdAt.getTime() - a.r.createdAt.getTime())
      .map((s) => s.r);
    const scored = mixByRole(ranked, (r) => r.author.role === UserRole.MENTOR);

    const skip = Math.max(Number.parseInt(cursor ?? '0', 10) || 0, 0);
    const page = scored.slice(skip, skip + take);
    const more = skip + take < scored.length;
    return {
      data: await this.toPostResponses(page, viewerId),
      nextCursor: more ? String(skip + take) : null,
    };
  }

  async createPost(userId: string, dto: CreateCommunityPostDto): Promise<CommunityPostResponse> {
    await this.assertCanWrite(userId);
    const text = this.checkPostText(dto.text);
    const isPoll = dto.type === CommunityPostType.POLL;
    if (!isPoll && (dto.options || dto.pollDays !== undefined)) {
      throw new BadRequestException('Only polls have options.');
    }
    const options = isPoll ? this.checkPollOptions(dto.options) : [];
    await this.assertUnderLimit('post', userId);
    const row = await this.prisma.communityPost.create({
      data: {
        authorId: userId,
        type: dto.type,
        text,
        theme: dto.theme ?? 0,
        align: dto.align ?? 'left',
        size: dto.size ?? 'M',
        bold: dto.bold ?? true,
        ...(isPoll && {
          pollEndsAt: new Date(
            Date.now() + (dto.pollDays ?? POLL_DEFAULT_DAYS) * 24 * 60 * 60 * 1000,
          ),
          pollOptions: { create: options.map((o, position) => ({ text: o, position })) },
        }),
      },
      include: { author: { select: AUTHOR_SELECT } },
    });
    const [res] = await this.toPostResponses([row], userId);
    return res;
  }

  async updatePost(
    userId: string,
    id: string,
    dto: UpdateCommunityPostDto,
  ): Promise<CommunityPostResponse> {
    const post = await this.findVisiblePost(id);
    if (post.authorId !== userId) throw new ForbiddenException('You can only edit your own posts.');
    await this.assertCanWrite(userId);
    const text = dto.text !== undefined ? this.checkPostText(dto.text) : undefined;

    const isPoll = post.type === CommunityPostType.POLL;
    if (dto.type && (dto.type === CommunityPostType.POLL) !== isPoll) {
      throw new BadRequestException(
        "A poll can't be turned into another kind of post, or the other way round.",
      );
    }
    let newOptions: string[] | undefined;
    if (dto.options) {
      if (!isPoll) throw new BadRequestException('Only polls have options.');
      newOptions = this.checkPollOptions(dto.options);
      const votes = await this.prisma.communityPollVote.count({ where: { postId: id } });
      if (votes > 0) {
        throw new ConflictException("The options can't change once people have voted.");
      }
    }

    if (newOptions) {
      const opts = newOptions;
      await this.prisma.$transaction([
        this.prisma.communityPollOption.deleteMany({ where: { postId: id } }),
        this.prisma.communityPollOption.createMany({
          data: opts.map((o, position) => ({ postId: id, text: o, position })),
        }),
      ]);
    }
    const row = await this.prisma.communityPost.update({
      where: { id },
      data: {
        ...(dto.type && { type: dto.type }),
        ...(text !== undefined && { text }),
        ...(dto.theme !== undefined && { theme: dto.theme }),
        ...(dto.align && { align: dto.align }),
        ...(dto.size && { size: dto.size }),
        ...(dto.bold !== undefined && { bold: dto.bold }),
        editedAt: new Date(),
      },
      include: { author: { select: AUTHOR_SELECT } },
    });
    const [res] = await this.toPostResponses([row], userId);
    return res;
  }

  async deletePost(userId: string, id: string): Promise<{ ok: true }> {
    const post = await this.findVisiblePost(id);
    if (post.authorId !== userId) throw new ForbiddenException('You can only delete your own posts.');
    await this.prisma.communityPost.update({
      where: { id },
      data: { status: CommunityContentStatus.DELETED },
    });
    return { ok: true };
  }

  async setReaction(
    userId: string,
    postId: string,
    reaction: CommunityReaction | null,
  ): Promise<{ counts: Record<CommunityReaction, number>; myReaction: CommunityReaction | null }> {
    const post = await this.findVisiblePost(postId);
    const isNew =
      !!reaction &&
      !(await this.prisma.communityPostReaction.findUnique({
        where: { postId_userId: { postId, userId } },
        select: { postId: true },
      }));
    if (reaction) {
      await this.prisma.communityPostReaction.upsert({
        where: { postId_userId: { postId, userId } },
        create: { postId, userId, reaction },
        update: { reaction },
      });
    } else {
      await this.prisma.communityPostReaction.deleteMany({ where: { postId, userId } });
    }
    const grouped = await this.prisma.communityPostReaction.groupBy({
      by: ['reaction'],
      where: { postId },
      _count: { _all: true },
    });
    const counts = emptyCounts();
    for (const g of grouped) counts[g.reaction] = g._count._all;

    // Each milestone is announced once per post: a Spark taken back and given
    // again can bring the count back to the same number.
    const total = Object.values(counts).reduce((a, b) => a + b, 0);
    if (isNew && post.authorId !== userId && SPARK_MILESTONES.includes(total)) {
      const title = `Your post reached ${total} Sparks`;
      const already = await this.prisma.notification.findFirst({
        where: {
          userId: post.authorId,
          type: NotificationType.SYSTEM,
          title,
          metadata: { path: ['postId'], equals: postId },
        },
        select: { id: true },
      });
      if (!already) {
        this.notify(
          post.authorId,
          title,
          `"${snippet(post.text)}" is helping people. Keep sharing.`,
          { postId },
        );
      }
    }
    return { counts, myReaction: reaction };
  }

  /** Casts or changes the viewer's vote. Allowed until the poll closes. */
  async votePoll(
    userId: string,
    postId: string,
    optionId: string,
  ): Promise<{ poll: CommunityPollResponse }> {
    const post = await this.findVisiblePost(postId);
    if (post.type !== CommunityPostType.POLL) {
      throw new BadRequestException('This post has no poll.');
    }
    if (post.pollEndsAt && post.pollEndsAt.getTime() <= Date.now()) {
      throw new ConflictException('This poll has ended.');
    }
    const option = await this.prisma.communityPollOption.findFirst({
      where: { id: optionId, postId },
      select: { id: true },
    });
    if (!option) throw new BadRequestException("That option isn't part of this poll.");
    await this.prisma.communityPollVote.upsert({
      where: { postId_userId: { postId, userId } },
      create: { postId, userId, optionId },
      update: { optionId },
    });
    const polls = await this.loadPolls([post], userId);
    return { poll: polls.get(postId)! };
  }

  /**
   * Who reacted to a post and with what, newest first (the list behind the
   * emoji summary on a post). [reaction] narrows it to one emoji; [cursor] is
   * how many rows were already loaded. People the viewer blocked, or who
   * blocked the viewer, are left out. An older INSPIRING reaction is reported
   * as HELPFUL (Spark), the same as the app shows it.
   */
  async listReactions(
    viewerId: string,
    postId: string,
    reaction?: CommunityReaction,
    cursor?: string,
  ): Promise<{
    counts: Record<CommunityReaction, number>;
    data: { user: CommunityAuthor; reaction: CommunityReaction; mine: boolean }[];
    nextCursor: string | null;
  }> {
    await this.findVisiblePost(postId);
    const blocked = await this.blockedIds(viewerId);
    const notBlocked = blocked.length > 0 ? { userId: { notIn: blocked } } : {};
    const kinds: CommunityReaction[] =
      reaction === CommunityReaction.HELPFUL
        ? [CommunityReaction.HELPFUL, CommunityReaction.INSPIRING]
        : reaction
          ? [reaction]
          : [];
    const take = REACTION_PAGE;
    const skip = Math.max(Number.parseInt(cursor ?? '0', 10) || 0, 0);

    const [grouped, rows] = await Promise.all([
      this.prisma.communityPostReaction.groupBy({
        by: ['reaction'],
        where: { postId, ...notBlocked },
        _count: { _all: true },
      }),
      this.prisma.communityPostReaction.findMany({
        where: { postId, ...notBlocked, ...(kinds.length > 0 && { reaction: { in: kinds } }) },
        orderBy: [{ createdAt: 'desc' }, { userId: 'asc' }],
        skip,
        take: take + 1,
        include: { user: { select: AUTHOR_SELECT } },
      }),
    ]);
    const counts = emptyCounts();
    for (const g of grouped) counts[g.reaction] = g._count._all;
    const hasMore = rows.length > take;
    const page = hasMore ? rows.slice(0, take) : rows;
    return {
      counts,
      data: page.map((r) => ({
        user: this.toAuthor(r.user),
        reaction:
          r.reaction === CommunityReaction.INSPIRING ? CommunityReaction.HELPFUL : r.reaction,
        mine: r.userId === viewerId,
      })),
      nextCursor: hasMore ? String(skip + take) : null,
    };
  }

  async setSaved(userId: string, postId: string, saved: boolean): Promise<{ saved: boolean }> {
    if (saved) {
      await this.findVisiblePost(postId);
      await this.prisma.communitySavedPost.upsert({
        where: { userId_postId: { userId, postId } },
        create: { userId, postId },
        update: {},
      });
    } else {
      await this.prisma.communitySavedPost.deleteMany({ where: { userId, postId } });
    }
    return { saved };
  }

  // ── Comments ───────────────────────────────────────────────────────────

  private toComment(
    c: { id: string; postId: string; parentId: string | null; text: string; createdAt: Date; authorId: string; author: AuthorRow },
    post: { authorId: string; type: CommunityPostType },
    viewerId: string,
    replies: CommunityCommentResponse[] = [],
  ): CommunityCommentResponse {
    return {
      id: c.id,
      postId: c.postId,
      parentId: c.parentId,
      text: c.text,
      createdAt: c.createdAt.toISOString(),
      author: this.toAuthor(c.author),
      mine: c.authorId === viewerId,
      canDelete: c.authorId === viewerId || post.authorId === viewerId,
      isAnswer:
        c.parentId === null &&
        post.type === CommunityPostType.ASK &&
        c.author.role === UserRole.MENTOR,
      replies,
    };
  }

  /**
   * A post's comments, a page of top-level comments at a time, each with its
   * replies. On an Ask post, mentors' comments come first (they are the
   * answers people are looking for). [cursor] is the number of top-level
   * comments already loaded.
   */
  async listComments(
    viewerId: string,
    postId: string,
    cursor?: string,
    limit?: number,
  ): Promise<{ data: CommunityCommentResponse[]; nextCursor: string | null }> {
    const post = await this.findVisiblePost(postId);
    const blocked = await this.blockedIds(viewerId);
    const take = Math.min(Math.max(limit ?? COMMENT_PAGE, 1), COMMENT_PAGE);
    const skip = Math.max(Number.parseInt(cursor ?? '0', 10) || 0, 0);
    const notBlocked = blocked.length > 0 ? { authorId: { notIn: blocked } } : {};

    const rows = await this.prisma.communityComment.findMany({
      where: {
        postId,
        parentId: null,
        status: CommunityContentStatus.VISIBLE,
        author: AUTHOR_NOT_BANNED,
        ...notBlocked,
      },
      orderBy: [
        // Enum order is ASPIRANT, MENTOR, ADMIN, so "desc" puts mentors first.
        ...(post.type === CommunityPostType.ASK ? [{ author: { role: 'desc' as const } }] : []),
        { createdAt: 'asc' as const },
        { id: 'asc' as const },
      ],
      skip,
      take: take + 1,
      include: { author: { select: AUTHOR_SELECT } },
    });
    const hasMore = rows.length > take;
    const page = hasMore ? rows.slice(0, take) : rows;

    const replyRows =
      page.length === 0
        ? []
        : await this.prisma.communityComment.findMany({
            where: {
              parentId: { in: page.map((c) => c.id) },
              status: CommunityContentStatus.VISIBLE,
              author: AUTHOR_NOT_BANNED,
              ...notBlocked,
            },
            orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
            take: 500,
            include: { author: { select: AUTHOR_SELECT } },
          });
    const repliesOf = new Map<string, CommunityCommentResponse[]>();
    for (const r of replyRows) {
      const list = repliesOf.get(r.parentId!) ?? [];
      list.push(this.toComment(r, post, viewerId));
      repliesOf.set(r.parentId!, list);
    }

    return {
      data: page.map((c) => this.toComment(c, post, viewerId, repliesOf.get(c.id) ?? [])),
      nextCursor: hasMore ? String(skip + take) : null,
    };
  }

  async addComment(
    userId: string,
    postId: string,
    dto: CreateCommunityCommentDto,
  ): Promise<CommunityCommentResponse> {
    const post = await this.findVisiblePost(postId);
    await this.assertCanWrite(userId);
    const text = dto.text.trim();
    if (!text) throw new BadRequestException('Write something first.');
    this.rejectAbuse(text);

    // Replies are one level deep: a reply to a reply goes under the same
    // top-level comment, but the person replied to is still notified.
    let parentId: string | null = null;
    let repliedTo: string | null = null;
    if (dto.parentId) {
      const parent = await this.prisma.communityComment.findUnique({
        where: { id: dto.parentId },
        include: { parent: { select: { status: true } } },
      });
      if (
        !parent ||
        parent.postId !== postId ||
        parent.status !== CommunityContentStatus.VISIBLE ||
        (parent.parent && parent.parent.status !== CommunityContentStatus.VISIBLE)
      ) {
        throw new NotFoundException('That comment is no longer available.');
      }
      parentId = parent.parentId ?? parent.id;
      repliedTo = parent.authorId;
    }

    await this.assertUnderLimit('comment', userId);
    const c = await this.prisma.communityComment.create({
      data: { postId, authorId: userId, text, parentId },
      include: { author: { select: AUTHOR_SELECT } },
    });

    const name = c.author.displayName;
    const meta = { postId, commentId: c.id };
    if (repliedTo && repliedTo !== userId && !(await this.blockedBetween(userId, repliedTo))) {
      this.notify(repliedTo, `${name} replied to your comment`, snippet(text), meta);
    }
    if (
      post.authorId !== userId &&
      post.authorId !== repliedTo &&
      !(await this.blockedBetween(userId, post.authorId))
    ) {
      this.notify(
        post.authorId,
        parentId ? `${name} replied on your post` : `${name} commented on your post`,
        snippet(text),
        meta,
      );
    }

    return this.toComment(c, post, userId);
  }

  async deleteComment(userId: string, id: string): Promise<{ ok: true }> {
    const c = await this.prisma.communityComment.findUnique({
      where: { id },
      include: { post: { select: { authorId: true } } },
    });
    if (!c || c.status !== CommunityContentStatus.VISIBLE) {
      throw new NotFoundException('This comment is no longer available.');
    }
    if (c.authorId !== userId && c.post.authorId !== userId) {
      throw new ForbiddenException('You can only delete your own comments.');
    }
    await this.prisma.communityComment.update({
      where: { id },
      data: { status: CommunityContentStatus.DELETED },
    });
    return { ok: true };
  }

  // ── Reports ────────────────────────────────────────────────────────────

  async report(userId: string, dto: CreateCommunityReportDto): Promise<{ ok: true }> {
    const post = await this.findVisiblePost(dto.postId);
    let targetAuthor = post.authorId;
    if (dto.commentId) {
      const c = await this.prisma.communityComment.findUnique({ where: { id: dto.commentId } });
      if (!c || c.postId !== post.id || c.status !== CommunityContentStatus.VISIBLE) {
        throw new NotFoundException('This comment is no longer available.');
      }
      targetAuthor = c.authorId;
    }
    if (targetAuthor === userId) throw new BadRequestException("You can't report your own post.");

    // One open report per person per post or comment is enough.
    const existing = await this.prisma.communityReport.findFirst({
      where: {
        reporterId: userId,
        postId: dto.postId,
        commentId: dto.commentId ?? null,
        status: CommunityReportStatus.OPEN,
      },
      select: { id: true },
    });
    if (existing) return { ok: true };

    await this.assertUnderLimit('report', userId);
    await this.prisma.communityReport.create({
      data: {
        reporterId: userId,
        postId: dto.postId,
        commentId: dto.commentId ?? null,
        reason: dto.reason,
        details: dto.details?.trim() || null,
      },
    });
    await this.maybeAutoHide(dto.postId, dto.commentId ?? null);
    return { ok: true };
  }

  /** Hides a post or comment once AUTO_HIDE_REPORTERS different people have
   * open reports on it. It stays in the admin queue, marked auto-hidden, for
   * an admin to confirm or bring back. */
  private async maybeAutoHide(postId: string, commentId: string | null): Promise<void> {
    const reporters = await this.prisma.communityReport.groupBy({
      by: ['reporterId'],
      where: { postId, commentId, status: CommunityReportStatus.OPEN },
    });
    if (reporters.length < AUTO_HIDE_REPORTERS) return;
    const data = {
      status: CommunityContentStatus.HIDDEN,
      hiddenBy: SYSTEM_HIDER,
      hiddenAt: new Date(),
    };
    if (commentId) {
      await this.prisma.communityComment.updateMany({
        where: { id: commentId, status: CommunityContentStatus.VISIBLE },
        data,
      });
    } else {
      await this.prisma.communityPost.updateMany({
        where: { id: postId, status: CommunityContentStatus.VISIBLE },
        data,
      });
    }
  }

  // ── Admin ──────────────────────────────────────────────────────────────

  private adminAuthor(u: { id: string; displayName: string; uniqueId: string | null; role: UserRole }) {
    return { id: u.id, displayName: u.displayName, uniqueId: u.uniqueId, role: u.role };
  }

  async adminListPosts(q: {
    status?: CommunityContentStatus | 'REPORTED';
    cursor?: string;
  }) {
    const where: Prisma.CommunityPostWhereInput =
      q.status === 'REPORTED'
        ? { reports: { some: { status: CommunityReportStatus.OPEN } } }
        : q.status
          ? { status: q.status }
          : {};
    const rows = await this.prisma.communityPost.findMany({
      where,
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: ADMIN_LIMIT + 1,
      include: {
        author: { select: { id: true, displayName: true, uniqueId: true, role: true } },
        _count: { select: { comments: true, reactions: true } },
        pollOptions: {
          orderBy: { position: 'asc' },
          select: { text: true, _count: { select: { votes: true } } },
        },
      },
      ...(q.cursor && { cursor: { id: q.cursor }, skip: 1 }),
    });
    const hasMore = rows.length > ADMIN_LIMIT;
    const page = hasMore ? rows.slice(0, ADMIN_LIMIT) : rows;
    const open = await this.prisma.communityReport.groupBy({
      by: ['postId'],
      where: { postId: { in: page.map((p) => p.id) }, status: CommunityReportStatus.OPEN },
      _count: { _all: true },
    });
    const openByPost = new Map(open.map((o) => [o.postId, o._count._all]));
    const banned = new Set(
      (
        await this.prisma.communityBan.findMany({
          where: { userId: { in: page.map((p) => p.authorId) } },
          select: { userId: true },
        })
      ).map((b) => b.userId),
    );
    return {
      data: page.map((p) => ({
        id: p.id,
        type: p.type,
        text: p.text,
        status: p.status,
        autoHidden: p.status === CommunityContentStatus.HIDDEN && p.hiddenBy === SYSTEM_HIDER,
        createdAt: p.createdAt.toISOString(),
        editedAt: p.editedAt?.toISOString() ?? null,
        hiddenAt: p.hiddenAt?.toISOString() ?? null,
        author: { ...this.adminAuthor(p.author), banned: banned.has(p.authorId) },
        commentCount: p._count.comments,
        reactionCount: p._count.reactions,
        openReports: openByPost.get(p.id) ?? 0,
        poll:
          p.type === CommunityPostType.POLL
            ? {
                endsAt: (p.pollEndsAt ?? p.createdAt).toISOString(),
                options: p.pollOptions.map((o) => ({ text: o.text, votes: o._count.votes })),
              }
            : null,
      })),
      nextCursor: hasMore ? page[page.length - 1].id : null,
    };
  }

  async adminListComments(postId: string) {
    const rows = await this.prisma.communityComment.findMany({
      where: { postId },
      orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
      take: 200,
      include: {
        author: { select: { id: true, displayName: true, uniqueId: true, role: true } },
        _count: { select: { reports: { where: { status: CommunityReportStatus.OPEN } } } },
      },
    });
    return {
      data: rows.map((c) => ({
        id: c.id,
        parentId: c.parentId,
        text: c.text,
        status: c.status,
        autoHidden: c.status === CommunityContentStatus.HIDDEN && c.hiddenBy === SYSTEM_HIDER,
        createdAt: c.createdAt.toISOString(),
        author: this.adminAuthor(c.author),
        openReports: c._count.reports,
      })),
    };
  }

  async adminSetPostStatus(adminId: string, id: string, status: 'VISIBLE' | 'HIDDEN') {
    const post = await this.prisma.communityPost.findUnique({ where: { id } });
    if (!post) throw new NotFoundException('Post not found');
    if (post.status === CommunityContentStatus.DELETED) {
      throw new BadRequestException('The author deleted this post.');
    }
    const hiding = status === 'HIDDEN';
    await this.prisma.communityPost.update({
      where: { id },
      data: { status, hiddenBy: hiding ? adminId : null, hiddenAt: hiding ? new Date() : null },
    });
    return { ok: true as const };
  }

  async adminSetCommentStatus(adminId: string, id: string, status: 'VISIBLE' | 'HIDDEN') {
    const c = await this.prisma.communityComment.findUnique({ where: { id } });
    if (!c) throw new NotFoundException('Comment not found');
    if (c.status === CommunityContentStatus.DELETED) {
      throw new BadRequestException('The author deleted this comment.');
    }
    const hiding = status === 'HIDDEN';
    await this.prisma.communityComment.update({
      where: { id },
      data: { status, hiddenBy: hiding ? adminId : null, hiddenAt: hiding ? new Date() : null },
    });
    return { ok: true as const };
  }

  async adminListReports(q: { status?: CommunityReportStatus; cursor?: string }) {
    const rows = await this.prisma.communityReport.findMany({
      where: q.status ? { status: q.status } : {},
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: ADMIN_LIMIT + 1,
      include: {
        reporter: { select: { id: true, displayName: true, uniqueId: true, role: true } },
        post: {
          select: {
            id: true,
            text: true,
            status: true,
            hiddenBy: true,
            author: { select: { id: true, displayName: true, uniqueId: true, role: true } },
            pollOptions: { orderBy: { position: 'asc' }, select: { text: true } },
          },
        },
        comment: {
          select: {
            id: true,
            text: true,
            status: true,
            hiddenBy: true,
            author: { select: { id: true, displayName: true, uniqueId: true, role: true } },
          },
        },
      },
      ...(q.cursor && { cursor: { id: q.cursor }, skip: 1 }),
    });
    const hasMore = rows.length > ADMIN_LIMIT;
    const page = hasMore ? rows.slice(0, ADMIN_LIMIT) : rows;
    const authorIds = page
      .map((r) => r.comment?.author.id ?? r.post?.author.id)
      .filter((v): v is string => !!v);
    const banned = new Set(
      (
        await this.prisma.communityBan.findMany({
          where: { userId: { in: authorIds } },
          select: { userId: true },
        })
      ).map((b) => b.userId),
    );
    return {
      data: page.map((r) => {
        const target = r.comment ?? r.post;
        const options = !r.comment && r.post ? r.post.pollOptions.map((o) => o.text) : [];
        return {
          id: r.id,
          kind: r.commentId ? ('COMMENT' as const) : ('POST' as const),
          reason: r.reason,
          details: r.details,
          status: r.status,
          adminNote: r.adminNote,
          createdAt: r.createdAt.toISOString(),
          resolvedAt: r.resolvedAt?.toISOString() ?? null,
          reporter: this.adminAuthor(r.reporter),
          postId: r.postId,
          commentId: r.commentId,
          target: target
            ? {
                text: target.text,
                options,
                status: target.status,
                autoHidden:
                  target.status === CommunityContentStatus.HIDDEN &&
                  target.hiddenBy === SYSTEM_HIDER,
                author: {
                  ...this.adminAuthor(target.author),
                  banned: banned.has(target.author.id),
                },
              }
            : null,
        };
      }),
      nextCursor: hasMore ? page[page.length - 1].id : null,
    };
  }

  async adminResolveReport(adminId: string, id: string, dto: ResolveCommunityReportDto) {
    const report = await this.prisma.communityReport.findUnique({ where: { id } });
    if (!report) throw new NotFoundException('Report not found');
    const closing = dto.status !== 'OPEN';

    await this.prisma.$transaction(async (tx) => {
      await tx.communityReport.update({
        where: { id },
        data: {
          status: dto.status,
          adminNote: dto.adminNote ?? report.adminNote,
          resolvedBy: closing ? adminId : null,
          resolvedAt: closing ? new Date() : null,
        },
      });
      const now = new Date();
      const autoHidden = {
        status: CommunityContentStatus.HIDDEN,
        hiddenBy: SYSTEM_HIDER,
      };

      if (!dto.hideContent) {
        if (!closing) return;
        // Closing reports without hiding means the admin found the content
        // fine: anything the report threshold hid comes back, and the other
        // open reports on it are closed the same way.
        const restore = {
          status: CommunityContentStatus.VISIBLE,
          hiddenBy: null,
          hiddenAt: null,
        };
        const restored = report.commentId
          ? await tx.communityComment.updateMany({
              where: { id: report.commentId, ...autoHidden },
              data: restore,
            })
          : report.postId
            ? await tx.communityPost.updateMany({
                where: { id: report.postId, ...autoHidden },
                data: restore,
              })
            : { count: 0 };
        if (restored.count > 0) {
          await tx.communityReport.updateMany({
            where: {
              id: { not: id },
              status: CommunityReportStatus.OPEN,
              postId: report.postId,
              commentId: report.commentId,
            },
            data: {
              status: dto.status,
              resolvedBy: adminId,
              resolvedAt: now,
              adminNote: 'Closed when an admin brought the content back.',
            },
          });
        }
        return;
      }

      // Hiding: also take over anything the threshold hid, so it shows as
      // hidden by an admin from now on.
      const hideWhere = (id: string) => ({
        id,
        OR: [{ status: CommunityContentStatus.VISIBLE }, autoHidden],
      });
      if (report.commentId) {
        await tx.communityComment.updateMany({
          where: hideWhere(report.commentId),
          data: { status: CommunityContentStatus.HIDDEN, hiddenBy: adminId, hiddenAt: now },
        });
      } else if (report.postId) {
        await tx.communityPost.updateMany({
          where: hideWhere(report.postId),
          data: { status: CommunityContentStatus.HIDDEN, hiddenBy: adminId, hiddenAt: now },
        });
      }
      // The content is gone, so other open reports on it are settled too.
      await tx.communityReport.updateMany({
        where: {
          id: { not: id },
          status: CommunityReportStatus.OPEN,
          postId: report.postId,
          commentId: report.commentId,
        },
        data: {
          status: CommunityReportStatus.RESOLVED,
          resolvedBy: adminId,
          resolvedAt: now,
          adminNote: 'Closed when the content was hidden.',
        },
      });
    });
    return { ok: true as const };
  }

  async adminListBans() {
    const rows = await this.prisma.communityBan.findMany({
      orderBy: { createdAt: 'desc' },
      take: 200,
      include: { user: { select: { id: true, displayName: true, uniqueId: true, role: true } } },
    });
    return {
      data: rows.map((b) => ({
        user: this.adminAuthor(b.user),
        reason: b.reason,
        createdAt: b.createdAt.toISOString(),
      })),
    };
  }

  async adminBan(adminId: string, dto: CreateCommunityBanDto) {
    const user = await this.prisma.user.findUnique({ where: { id: dto.userId }, select: { id: true } });
    if (!user) throw new NotFoundException('User not found');
    await this.prisma.communityBan.upsert({
      where: { userId: dto.userId },
      create: { userId: dto.userId, reason: dto.reason?.trim() || null, bannedBy: adminId },
      update: { reason: dto.reason?.trim() || null, bannedBy: adminId },
    });
    return { ok: true as const };
  }

  async adminUnban(userId: string) {
    await this.prisma.communityBan.deleteMany({ where: { userId } });
    return { ok: true as const };
  }

  // ── Admin: the word list ───────────────────────────────────────────────

  async adminListWords() {
    const rules = await this.prisma.communityWordRule.findMany({
      orderBy: { createdAt: 'desc' },
    });
    const pick = (kind: CommunityWordKind) =>
      rules
        .filter((r) => r.kind === kind)
        .map((r) => ({ word: r.word, createdAt: r.createdAt.toISOString() }));
    return {
      builtIn: [...BLOCKED_WORDS].sort(),
      added: pick(CommunityWordKind.BLOCK),
      allowed: pick(CommunityWordKind.ALLOW),
    };
  }

  /** Adds a word to block, or clears one (ALLOW) so it is no longer blocked. */
  async adminSetWord(adminId: string, rawWord: string, kind: 'BLOCK' | 'ALLOW') {
    const word = rawWord.trim().toLowerCase();
    if (!/^[\p{L}\p{M}]{2,40}$/u.test(word)) {
      throw new BadRequestException('Use one word, letters only, 2 to 40 characters.');
    }
    if (kind === 'ALLOW' && !BLOCKED_WORDS.includes(word)) {
      const added = await this.prisma.communityWordRule.findUnique({ where: { word } });
      if (!added) {
        throw new BadRequestException("That word isn't blocked, so there's nothing to allow.");
      }
      // Allowing a word an admin added just removes it.
      await this.prisma.communityWordRule.delete({ where: { word } });
    } else if (kind === 'BLOCK' && BLOCKED_WORDS.includes(word)) {
      // Already built in: blocking it again only needs any ALLOW cleared.
      await this.prisma.communityWordRule.deleteMany({ where: { word } });
    } else {
      await this.prisma.communityWordRule.upsert({
        where: { word },
        create: { word, kind, createdBy: adminId },
        update: { kind, createdBy: adminId },
      });
    }
    this.wordList.invalidate();
    return this.adminListWords();
  }

  /** Removes an admin rule: an added word stops being blocked, an allowed
   * built-in word is blocked again. */
  async adminRemoveWord(rawWord: string) {
    await this.prisma.communityWordRule.deleteMany({
      where: { word: rawWord.trim().toLowerCase() },
    });
    this.wordList.invalidate();
    return this.adminListWords();
  }

  /** What the filters would say about [text], without posting anything. */
  async adminCheckText(text: string) {
    return {
      blockedWords: await this.wordList.find(text),
      contacts: findContactInfo(text),
    };
  }
}
