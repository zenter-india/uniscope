import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Injectable,
  NotFoundException,
  UnprocessableEntityException,
} from '@nestjs/common';
import {
  CommunityContentStatus,
  CommunityPostType,
  CommunityReaction,
  CommunityReportStatus,
  Prisma,
  UserRole,
} from '@prisma/client';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import { AvatarService } from '../avatar/avatar.service.js';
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
import { BLOCKED_WORDS, findBlockedWords } from './moderation/blocked-words.js';
import { findContactInfo } from './moderation/contact-info.js';

const DEFAULT_LIMIT = 20;
const MAX_LIMIT = 50;
const COMMENT_PAGE = 30;
const ADMIN_LIMIT = 50;

/** Per-user limits, counted over the last hour, so nobody can flood the feed. */
const POSTS_PER_HOUR = 10;
const COMMENTS_PER_HOUR = 30;
const REPORTS_PER_HOUR = 20;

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
  text: string;
  createdAt: string;
  author: CommunityAuthor;
  mine: boolean;
  /** The viewer may delete it: their own comment, or any comment on their post. */
  canDelete: boolean;
}

const emptyCounts = (): Record<CommunityReaction, number> => ({
  HELPFUL: 0,
  SAME_HERE: 0,
  INSPIRING: 0,
});

/** Characters the reader sees (the *highlight* stars are formatting). */
const visibleLength = (text: string) => text.replace(/\*/g, '').trim().length;

/**
 * The Home community feed (UNI-41): text-only posts by aspirants and mentors,
 * with reactions, saves, comments and reports. Every post and comment passes
 * the blocked-words check before it is saved; anything that slips through is
 * reported and handled by an admin from the panel's Community page.
 */
@Injectable()
export class CommunityService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly avatars: AvatarService,
  ) {}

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

  /** Rejects text with abusive words or contact details. The 422 carries a
   * `reason` ('ABUSE' | 'CONTACT') and the exact strings to remove in
   * `blockedWords`, so the app can point at them. */
  private rejectAbuse(text: string): void {
    const words = findBlockedWords(text);
    if (words.length > 0) {
      throw new UnprocessableEntityException({
        statusCode: HttpStatus.UNPROCESSABLE_ENTITY,
        error: 'Unprocessable Entity',
        reason: 'ABUSE',
        message:
          'Please keep it respectful. Remove the highlighted words and try again.',
        blockedWords: words,
      });
    }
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
    this.rejectAbuse(trimmed);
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
      this.prisma.communityComment.groupBy({
        by: ['postId'],
        where: { postId: { in: ids }, status: CommunityContentStatus.VISIBLE },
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
    const post = await this.prisma.communityPost.findUnique({ where: { id } });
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

  blockedWords(): { words: readonly string[] } {
    return { words: BLOCKED_WORDS };
  }

  async listPosts(
    viewerId: string,
    q: { type?: CommunityPostType; saved?: boolean; mine?: boolean; cursor?: string; limit?: number },
  ): Promise<{ data: CommunityPostResponse[]; nextCursor: string | null }> {
    const take = Math.min(Math.max(q.limit ?? DEFAULT_LIMIT, 1), MAX_LIMIT);
    const blocked = await this.blockedIds(viewerId);
    const where: Prisma.CommunityPostWhereInput = {
      status: CommunityContentStatus.VISIBLE,
      ...(q.type && { type: q.type }),
      ...(q.mine && { authorId: viewerId }),
      ...(!q.mine && blocked.length > 0 && { authorId: { notIn: blocked } }),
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
    await this.findVisiblePost(postId);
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

  async listComments(
    viewerId: string,
    postId: string,
    cursor?: string,
  ): Promise<{ data: CommunityCommentResponse[]; nextCursor: string | null }> {
    const post = await this.findVisiblePost(postId);
    const blocked = await this.blockedIds(viewerId);
    const rows = await this.prisma.communityComment.findMany({
      where: {
        postId,
        status: CommunityContentStatus.VISIBLE,
        ...(blocked.length > 0 && { authorId: { notIn: blocked } }),
      },
      orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
      take: COMMENT_PAGE + 1,
      include: { author: { select: AUTHOR_SELECT } },
      ...(cursor && { cursor: { id: cursor }, skip: 1 }),
    });
    const hasMore = rows.length > COMMENT_PAGE;
    const page = hasMore ? rows.slice(0, COMMENT_PAGE) : rows;
    return {
      data: page.map((c) => ({
        id: c.id,
        postId: c.postId,
        text: c.text,
        createdAt: c.createdAt.toISOString(),
        author: this.toAuthor(c.author),
        mine: c.authorId === viewerId,
        canDelete: c.authorId === viewerId || post.authorId === viewerId,
      })),
      nextCursor: hasMore ? page[page.length - 1].id : null,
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
    await this.assertUnderLimit('comment', userId);
    const c = await this.prisma.communityComment.create({
      data: { postId, authorId: userId, text },
      include: { author: { select: AUTHOR_SELECT } },
    });
    return {
      id: c.id,
      postId: c.postId,
      text: c.text,
      createdAt: c.createdAt.toISOString(),
      author: this.toAuthor(c.author),
      mine: true,
      canDelete: true,
    };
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
    return { ok: true };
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
        text: c.text,
        status: c.status,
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
            author: { select: { id: true, displayName: true, uniqueId: true, role: true } },
            pollOptions: { orderBy: { position: 'asc' }, select: { text: true } },
          },
        },
        comment: {
          select: {
            id: true,
            text: true,
            status: true,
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
      if (!dto.hideContent) return;
      const now = new Date();
      if (report.commentId) {
        await tx.communityComment.updateMany({
          where: { id: report.commentId, status: CommunityContentStatus.VISIBLE },
          data: { status: CommunityContentStatus.HIDDEN, hiddenBy: adminId, hiddenAt: now },
        });
      } else if (report.postId) {
        await tx.communityPost.updateMany({
          where: { id: report.postId, status: CommunityContentStatus.VISIBLE },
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
}
