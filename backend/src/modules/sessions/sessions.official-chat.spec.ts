import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { SessionType, UserRole } from '@prisma/client';
import { SessionsService } from './sessions.service';

/**
 * The official Uniscope account is chat only. It can start a chat with any
 * active student or mentor (startChatWithStudent) and find them by name or ID
 * (searchUsersForOfficial); ordinary mentors keep their old, narrower rules.
 */
describe('SessionsService: official Uniscope account chats', () => {
  const OFFICIAL = 'official-1';
  const STUDENT = 'student-1';

  interface BuildOptions {
    /** The user starting the chat / searching. */
    caller?: { role: UserRole; isOfficial: boolean } | null;
    /** What the "is this an active student or mentor" lookup finds. */
    target?: { id: string } | null;
    existingChat?: { id: string } | null;
    sharedSession?: { id: string } | null;
    blocked?: boolean;
  }

  function build(options: BuildOptions = {}) {
    const {
      caller = { role: UserRole.ASPIRANT, isOfficial: true },
      target = { id: STUDENT },
      existingChat = null,
      sharedSession = null,
      blocked = false,
    } = options;
    const prisma = {
      user: {
        findUnique: jest.fn().mockResolvedValue(caller),
        findFirst: jest.fn().mockResolvedValue(target),
        findMany: jest
          .fn<Promise<unknown[]>, [{ where: unknown; take: number }]>()
          .mockResolvedValue([]),
      },
      session: {
        // The shared-session lookup has no `type`; the existing-chat one does.
        findFirst: jest.fn((args: { where: { type?: SessionType } }) =>
          Promise.resolve(args.where.type ? existingChat : sharedSession),
        ),
        create: jest.fn().mockResolvedValue({ id: 'session-new' }),
        update: jest.fn().mockResolvedValue({}),
      },
    };
    const chatService = {
      ensureChannelForSession: jest.fn().mockResolvedValue({ id: 'channel-1' }),
    };
    const notificationsService = { send: jest.fn().mockResolvedValue({}) };
    const blocksService = {
      isBlockedEitherDirection: jest.fn().mockResolvedValue(blocked),
    };
    const avatarService = {
      publicUrl: jest.fn((id: string, key: string | null) =>
        key ? `https://img/${id}` : null,
      ),
    };
    const service = new SessionsService(
      prisma as never,
      {} as never,
      chatService as never,
      {} as never,
      {} as never,
      notificationsService as never,
      blocksService as never,
      avatarService as never,
      {} as never,
    );
    const toResponseById = jest
      .spyOn(
        service as unknown as {
          toResponseById: (id: string) => Promise<unknown>;
        },
        'toResponseById',
      )
      .mockImplementation((id: string) => Promise.resolve({ id }));
    return { service, prisma, notificationsService, toResponseById };
  }

  describe('startChatWithStudent', () => {
    it('lets the official account start a chat with a user it never had a session with', async () => {
      const { service, prisma, notificationsService } = build();
      const result = await service.startChatWithStudent(OFFICIAL, STUDENT);

      expect(result).toEqual({ id: 'session-new' });
      // Official sits in the mentor seat, the user in the aspirant seat, chat
      // only, and chat is free.
      expect(prisma.session.create).toHaveBeenCalledWith({
        data: {
          aspirantId: STUDENT,
          mentorId: OFFICIAL,
          type: SessionType.CHAT,
          ratePerMinuteMinor: 0,
        },
      });
      // No "must already share a session" lookup for the official account.
      expect(prisma.session.findFirst).toHaveBeenCalledTimes(1);
      expect(notificationsService.send).toHaveBeenCalledWith(
        expect.objectContaining({
          userId: STUDENT,
          body: 'Uniscope started a chat with you.',
        }),
      );
    });

    it('reuses an existing chat instead of opening a second one', async () => {
      const { service, prisma } = build({ existingChat: { id: 'old-chat' } });
      const result = await service.startChatWithStudent(OFFICIAL, STUDENT);
      expect(result).toEqual({ id: 'old-chat' });
      expect(prisma.session.create).not.toHaveBeenCalled();
    });

    it('404s a target that is banned, erased, an admin or the official account', async () => {
      // The target lookup filters on all of those; no match means not found.
      const { service, prisma } = build({ target: null });
      await expect(
        service.startChatWithStudent(OFFICIAL, STUDENT),
      ).rejects.toBeInstanceOf(NotFoundException);
      expect(prisma.session.create).not.toHaveBeenCalled();
    });

    it('404s when either side has blocked the other', async () => {
      const { service, prisma } = build({ blocked: true });
      await expect(
        service.startChatWithStudent(OFFICIAL, STUDENT),
      ).rejects.toBeInstanceOf(NotFoundException);
      expect(prisma.session.create).not.toHaveBeenCalled();
    });

    it('keeps the old rule for an ordinary mentor: only students they already share a session with', async () => {
      const { service, prisma } = build({
        caller: { role: UserRole.MENTOR, isOfficial: false },
        sharedSession: null,
      });
      await expect(
        service.startChatWithStudent('mentor-1', STUDENT),
      ).rejects.toBeInstanceOf(ForbiddenException);
      expect(prisma.session.create).not.toHaveBeenCalled();
    });

    it('still refuses an ordinary student', async () => {
      const { service } = build({
        caller: { role: UserRole.ASPIRANT, isOfficial: false },
      });
      await expect(
        service.startChatWithStudent('student-2', STUDENT),
      ).rejects.toBeInstanceOf(ForbiddenException);
    });
  });

  describe('searchUsersForOfficial', () => {
    it('refuses anyone but the official account', async () => {
      const { service, prisma } = build({
        caller: { role: UserRole.MENTOR, isOfficial: false },
      });
      await expect(
        service.searchUsersForOfficial('mentor-1', 'ann'),
      ).rejects.toBeInstanceOf(ForbiddenException);
      expect(prisma.user.findMany).not.toHaveBeenCalled();
    });

    it('needs two characters before it searches', async () => {
      const { service, prisma } = build();
      await expect(
        service.searchUsersForOfficial(OFFICIAL, ' a '),
      ).resolves.toEqual([]);
      expect(prisma.user.findMany).not.toHaveBeenCalled();
    });

    it('finds active students and mentors by name or ID start, never itself', async () => {
      const { service, prisma } = build();
      prisma.user.findMany.mockResolvedValue([
        {
          id: 'u1',
          displayName: 'Anna',
          uniqueId: 'A44260000001',
          role: UserRole.ASPIRANT,
          profile: { avatarKey: 'k', updatedAt: new Date(0) },
        },
        {
          id: 'u2',
          displayName: 'Anil',
          uniqueId: null,
          role: UserRole.MENTOR,
          profile: null,
        },
      ]);

      const rows = await service.searchUsersForOfficial(OFFICIAL, ' an ');

      const query = prisma.user.findMany.mock.calls[0][0];
      expect(query.take).toBe(20);
      expect(query.where).toEqual({
        id: { not: OFFICIAL },
        isActive: true,
        isBanned: false,
        deletedAt: null,
        isOfficial: false,
        role: { in: [UserRole.ASPIRANT, UserRole.MENTOR] },
        OR: [
          { displayName: { contains: 'an', mode: 'insensitive' } },
          { uniqueId: { startsWith: 'AN' } },
        ],
      });
      expect(rows).toEqual([
        {
          id: 'u1',
          displayName: 'Anna',
          uniqueId: 'A44260000001',
          role: UserRole.ASPIRANT,
          avatarUrl: 'https://img/u1',
        },
        {
          id: 'u2',
          displayName: 'Anil',
          uniqueId: null,
          role: UserRole.MENTOR,
          avatarUrl: null,
        },
      ]);
    });
  });
});
