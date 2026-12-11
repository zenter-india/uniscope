import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { SessionStatus, SessionType, VerificationStatus } from '@prisma/client';
import type { JwtPayload } from '../../auth/decorators/current-user.decorator.js';
import type { PrismaService } from '../../database/prisma/prisma.service.js';
import type { BlocksService } from '../blocks/blocks.service.js';
import { ChatController } from './chat.controller.js';
import type { ChatService } from './chat.service.js';

// Authorization boundary for CHAT-session messaging (see AUTHZ-002-style
// coverage elsewhere in this project): a caller must be a real party to the
// session, the session must actually be a CHAT session in a chattable
// status, and neither party may send while the other side of a mutual
// block is in effect. Reading history stays available through a block —
// only sendMessage is gated (see ChatController doc comment).
describe('ChatController', () => {
  const sessionId = 's1';
  const aspirantId = 'aspirant-1';
  const mentorId = 'mentor-1';
  const strangerId = 'stranger-1';

  function baseSession(overrides: Partial<Record<string, unknown>> = {}) {
    return {
      id: sessionId,
      aspirantId,
      mentorId,
      type: SessionType.CHAT,
      status: SessionStatus.ACCEPTED,
      ...overrides,
    };
  }

  function controllerWith({
    session,
    isBlocked = false,
    verificationStatus = VerificationStatus.VERIFIED,
    officialInChat = false,
    storyAuthorOk = true,
  }: {
    session: ReturnType<typeof baseSession> | null;
    isBlocked?: boolean;
    verificationStatus?: VerificationStatus;
    /** One of the two people in the chat is the official Uniscope account. */
    officialInChat?: boolean;
    /** Whether a story id the caller sends is a live story by the other person. */
    storyAuthorOk?: boolean;
  }) {
    const prisma = {
      session: {
        findFirst: jest.fn().mockResolvedValue(session),
      },
      // sendMessage refuses accounts that are UNDER_REVIEW (assertNotUnderReview).
      // findFirst answers "is anyone here the official Uniscope account?" —
      // sendMessage must NOT ask it: chat with the official account is allowed.
      user: {
        findUnique: jest.fn().mockResolvedValue({ verificationStatus }),
        findFirst: jest
          .fn()
          .mockResolvedValue(officialInChat ? { id: 'official' } : null),
      },
    } as unknown as PrismaService;
    const chatService = {
      ensureChannelForSession: jest.fn().mockResolvedValue({ id: 'channel-1' }),
      listMessages: jest
        .fn()
        .mockResolvedValue({ messages: [], hasMore: false }),
      sendMessage: jest.fn().mockResolvedValue({ id: 'm1' }),
      resolveStoryRef: jest
        .fn()
        .mockImplementation((postId: string) =>
          Promise.resolve(storyAuthorOk ? postId : null),
        ),
      connectionInfo: jest.fn().mockReturnValue({}),
      markRead: jest.fn().mockResolvedValue(undefined),
    } as unknown as ChatService;
    const blocksService = {
      isBlockedEitherDirection: jest.fn().mockResolvedValue(isBlocked),
    } as unknown as BlocksService;
    return Object.assign(new ChatController(chatService, blocksService, prisma), {
      // Typed as the jest mocks they really are, so `expect(mocks.x)` does not
      // look like passing an unbound class method around (unbound-method).
      mocks: chatService as unknown as {
        resolveStoryRef: jest.Mock;
        sendMessage: jest.Mock;
      },
    });
  }

  it('404s a caller who is not a party to the session (existence not leaked)', async () => {
    // findFirst's own where clause already filters to sessions the caller
    // is a party to — a non-party's lookup finds nothing, indistinguishable
    // from the session simply not existing.
    const controller = controllerWith({ session: null });
    await expect(
      controller.listMessages(sessionId, { sub: strangerId } as JwtPayload, {}),
    ).rejects.toBeInstanceOf(NotFoundException);
  });

  it('403s a participant on a session that is not a CHAT session', async () => {
    const controller = controllerWith({
      session: baseSession({ type: SessionType.AUDIO_CALL }),
    });
    await expect(
      controller.listMessages(sessionId, { sub: aspirantId } as JwtPayload, {}),
    ).rejects.toBeInstanceOf(ForbiddenException);
  });

  it.each([
    SessionStatus.PENDING,
    SessionStatus.REJECTED,
    SessionStatus.EXPIRED,
  ])(
    '403s a participant while the session is %s (not yet/no longer chattable)',
    async (status) => {
      const controller = controllerWith({ session: baseSession({ status }) });
      await expect(
        controller.listMessages(
          sessionId,
          { sub: aspirantId } as JwtPayload,
          {},
        ),
      ).rejects.toBeInstanceOf(ForbiddenException);
    },
  );

  it.each([
    SessionStatus.ACCEPTED,
    SessionStatus.IN_PROGRESS,
    SessionStatus.COMPLETED,
  ])(
    'allows a participant to read history while the session is %s',
    async (status) => {
      const controller = controllerWith({ session: baseSession({ status }) });
      await expect(
        controller.listMessages(
          sessionId,
          { sub: aspirantId } as JwtPayload,
          {},
        ),
      ).resolves.toBeDefined();
    },
  );

  it('lets either participant read history even if the pair has since blocked each other', async () => {
    const controller = controllerWith({
      session: baseSession(),
      isBlocked: true,
    });
    await expect(
      controller.listMessages(sessionId, { sub: aspirantId } as JwtPayload, {}),
    ).resolves.toBeDefined();
  });

  it('403s sendMessage when the pair has blocked each other (either party, either direction)', async () => {
    const controller = controllerWith({
      session: baseSession(),
      isBlocked: true,
    });
    await expect(
      controller.sendMessage(sessionId, { sub: aspirantId } as JwtPayload, {
        text: 'hi',
      }),
    ).rejects.toBeInstanceOf(ForbiddenException);
    await expect(
      controller.sendMessage(sessionId, { sub: mentorId } as JwtPayload, {
        text: 'hi',
      }),
    ).rejects.toBeInstanceOf(ForbiddenException);
  });

  it('403s sendMessage for an account that is UNDER_REVIEW', async () => {
    const controller = controllerWith({
      session: baseSession(),
      verificationStatus: VerificationStatus.UNDER_REVIEW,
    });
    await expect(
      controller.sendMessage(sessionId, { sub: aspirantId } as JwtPayload, {
        text: 'hi',
      }),
    ).rejects.toBeInstanceOf(ForbiddenException);
  });

  it('lets both sides message when one of them is the official Uniscope account', async () => {
    // The official account starts chats and the user can reply: chat is the
    // one thing it does (calls are refused at POST /sessions instead).
    const controller = controllerWith({
      session: baseSession(),
      officialInChat: true,
    });
    await expect(
      controller.sendMessage(sessionId, { sub: aspirantId } as JwtPayload, {
        text: 'a reply',
      }),
    ).resolves.toEqual({ id: 'm1' });
    await expect(
      controller.sendMessage(sessionId, { sub: mentorId } as JwtPayload, {
        text: 'from Uniscope',
      }),
    ).resolves.toEqual({ id: 'm1' });
  });

  it('sends successfully for an unblocked participant', async () => {
    const controller = controllerWith({ session: baseSession() });
    const result = await controller.sendMessage(
      sessionId,
      { sub: aspirantId } as JwtPayload,
      { text: 'hello' },
    );
    expect(result).toEqual({ id: 'm1' });
  });

  describe('replying to a story', () => {
    const storyId = '11111111-1111-4111-8111-111111111111';

    it('keeps the story and the reaction when it is a live story by the other person', async () => {
      const controller = controllerWith({ session: baseSession() });
      await controller.sendMessage(sessionId, { sub: aspirantId } as JwtPayload, {
        text: 'Loved it',
        storyPostId: storyId,
        storyReaction: 'LOVED',
      });
      // the other person in the chat (not the caller) must own the story
      expect(controller.mocks.resolveStoryRef).toHaveBeenCalledWith(
        storyId,
        mentorId,
      );
      expect(controller.mocks.sendMessage).toHaveBeenCalledWith(
        'channel-1',
        aspirantId,
        'Loved it',
        undefined,
        { postId: storyId, reaction: 'LOVED' },
      );
    });

    it('works the other way round: a mentor replying to a student', async () => {
      const controller = controllerWith({ session: baseSession() });
      await controller.sendMessage(sessionId, { sub: mentorId } as JwtPayload, {
        text: 'Nice',
        storyPostId: storyId,
      });
      expect(controller.mocks.resolveStoryRef).toHaveBeenCalledWith(
        storyId,
        aspirantId,
      );
    });

    it('sends a plain message when the story has expired or is not theirs', async () => {
      const controller = controllerWith({
        session: baseSession(),
        storyAuthorOk: false,
      });
      await controller.sendMessage(sessionId, { sub: aspirantId } as JwtPayload, {
        text: 'Nice',
        storyPostId: storyId,
        storyReaction: 'LOVED',
      });
      expect(controller.mocks.sendMessage).toHaveBeenCalledWith(
        'channel-1',
        aspirantId,
        'Nice',
        undefined,
        undefined,
      );
    });

    it('does not look anything up for an ordinary message', async () => {
      const controller = controllerWith({ session: baseSession() });
      await controller.sendMessage(sessionId, { sub: aspirantId } as JwtPayload, {
        text: 'hello',
      });
      expect(controller.mocks.resolveStoryRef).not.toHaveBeenCalled();
    });
  });
});
