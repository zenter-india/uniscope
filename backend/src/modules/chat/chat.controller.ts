import {
  Body,
  Controller,
  ForbiddenException,
  Get,
  NotFoundException,
  Param,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { Session, SessionStatus, SessionType } from '@prisma/client';
import { CurrentUser } from '../../auth/decorators/current-user.decorator.js';
import type { JwtPayload } from '../../auth/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard.js';
import { BlocksService } from '../blocks/blocks.service.js';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import { assertNotUnderReview } from '../../common/helpers/account-review.helper.js';
import { ChatService } from './chat.service.js';
import { ListMessagesDto } from './dto/list-messages.dto.js';
import { SendMessageDto } from './dto/send-message.dto.js';

/** Chat is readable/writable once the mentor has accepted, through session
 * completion (so either party can still read history afterward). */
const CHATTABLE_STATUSES: SessionStatus[] = [
  SessionStatus.ACCEPTED,
  SessionStatus.IN_PROGRESS,
  SessionStatus.COMPLETED,
];

@UseGuards(JwtAuthGuard)
@Controller('sessions/:sessionId/chat')
export class ChatController {
  constructor(
    private readonly chatService: ChatService,
    private readonly blocksService: BlocksService,
    private readonly prisma: PrismaService,
  ) {}

  /** Same authorization shape as the pre-migration Stream Chat token
   * endpoint — 404 (not 403) for a session the user isn't party to, avoids
   * existence-leak. Lazily provisions the ChatChannel on first request. */
  private async requireChannel(sessionId: string, userId: string) {
    const session = await this.prisma.session.findFirst({
      where: {
        id: sessionId,
        OR: [{ aspirantId: userId }, { mentorId: userId }],
      },
    });
    if (!session) {
      throw new NotFoundException(`Session '${sessionId}' not found`);
    }
    if (session.type !== SessionType.CHAT) {
      throw new ForbiddenException('This session is not a chat session');
    }
    if (!CHATTABLE_STATUSES.includes(session.status)) {
      throw new ForbiddenException(
        `Chat is not available while the session is ${session.status}`,
      );
    }
    const channel = await this.chatService.ensureChannelForSession(sessionId);
    return { channel, session };
  }

  /** Reading history stays available even if either party has since
   * blocked the other (matches the rest of the app: a block never erases
   * existing access to something already shared, only stops new activity —
   * see BlocksModule doc comment) — only sendMessage is gated. */
  @Get('messages')
  async listMessages(
    @Param('sessionId') sessionId: string,
    @CurrentUser() user: JwtPayload,
    @Query() query: ListMessagesDto,
  ) {
    const { channel } = await this.requireChannel(sessionId, user.sub);
    const page = await this.chatService.listMessages(channel.id, query.before);
    // Only the newest page (no `before` cursor) counts as "read the
    // latest" — a load-older-history page shouldn't clear an unread badge
    // for messages the caller hasn't actually scrolled back to.
    if (!query.before) {
      void this.chatService.markRead(channel.id, user.sub);
    }
    return {
      ...this.chatService.connectionInfo(channel.id),
      channelId: channel.id,
      ...page,
    };
  }

  @Post('messages')
  async sendMessage(
    @Param('sessionId') sessionId: string,
    @CurrentUser() user: JwtPayload,
    @Body() dto: SendMessageDto,
  ) {
    const { channel, session } = await this.requireChannel(sessionId, user.sub);
    await assertNotUnderReview(this.prisma, user.sub);
    // The official Uniscope account chats like anyone else once a chat exists
    // (it starts them: SessionsService.startChatWithStudent); only booking
    // and calls are closed to it, and those are guarded at POST /sessions.
    await this.forbidIfBlocked(session, user.sub);
    // A reply to a story only keeps the story when it is still up and the
    // other person's; otherwise it is just a normal message.
    const otherPartyId =
      user.sub === session.aspirantId ? session.mentorId : session.aspirantId;
    const storyPostId = dto.storyPostId
      ? await this.chatService.resolveStoryRef(dto.storyPostId, otherPartyId)
      : null;
    return this.chatService.sendMessage(
      channel.id,
      user.sub,
      dto.text,
      dto.clientMessageId,
      storyPostId
        ? { postId: storyPostId, reaction: dto.storyReaction }
        : undefined,
    );
  }

  /** A session's two parties are always exactly the aspirant and the
   * mentor, so "the other party" is just whichever of those isn't the
   * caller — no separate participant lookup needed. */
  private async forbidIfBlocked(
    session: Session,
    callerId: string,
  ): Promise<void> {
    const otherPartyId =
      callerId === session.aspirantId ? session.mentorId : session.aspirantId;
    const blocked = await this.blocksService.isBlockedEitherDirection(
      callerId,
      otherPartyId,
    );
    if (blocked) {
      throw new ForbiddenException(
        'You cannot message this user — one of you has blocked the other',
      );
    }
  }
}
