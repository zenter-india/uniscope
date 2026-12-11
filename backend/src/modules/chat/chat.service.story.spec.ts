import type { ConfigService } from '@nestjs/config';
import type { SupabaseClient } from '@supabase/supabase-js';
import type { PrismaService } from '../../database/prisma/prisma.service.js';
import type { NotificationsService } from '../notifications/notifications.service.js';
import { ChatService } from './chat.service.js';

// A message can reply to someone's story. The server must only keep the story
// when it is still up and belongs to the other person, and the chat must say
// "Story unavailable" once it has gone.
describe('ChatService story replies', () => {
  const hour = 3_600_000;

  function serviceWith(post: Record<string, unknown> | null, posts = [post]) {
    const prisma = {
      communityPost: {
        findUnique: jest.fn().mockResolvedValue(post),
        findMany: jest.fn().mockResolvedValue(posts.filter(Boolean)),
      },
      chatMessage: {
        findMany: jest.fn(),
      },
    } as unknown as PrismaService;
    const config = {
      get: () => ({ url: 'http://x', anonKey: 'k' }),
    } as unknown as ConfigService;
    return {
      prisma,
      service: new ChatService(
        prisma,
        config,
        {} as unknown as NotificationsService,
        {} as unknown as SupabaseClient,
      ),
    };
  }

  const liveStory = (over: Record<string, unknown> = {}) => ({
    id: 'p1',
    authorId: 'mentor-1',
    type: 'STORY',
    status: 'VISIBLE',
    text: 'A day on campus',
    theme: 3,
    createdAt: new Date(Date.now() - 2 * hour),
    ...over,
  });

  describe('resolveStoryRef', () => {
    it('keeps a live story by the other person', async () => {
      const { service } = serviceWith(liveStory());
      await expect(service.resolveStoryRef('p1', 'mentor-1')).resolves.toBe(
        'p1',
      );
    });

    it('drops a story that is not theirs', async () => {
      const { service } = serviceWith(liveStory({ authorId: 'someone-else' }));
      await expect(service.resolveStoryRef('p1', 'mentor-1')).resolves.toBeNull();
    });

    it('drops a story older than 24 hours', async () => {
      const { service } = serviceWith(
        liveStory({ createdAt: new Date(Date.now() - 25 * hour) }),
      );
      await expect(service.resolveStoryRef('p1', 'mentor-1')).resolves.toBeNull();
    });

    it('drops a deleted or hidden story, and a post that is not a story', async () => {
      for (const over of [
        { status: 'DELETED' },
        { status: 'HIDDEN' },
        { type: 'INSIGHT' },
      ]) {
        const { service } = serviceWith(liveStory(over));
        await expect(
          service.resolveStoryRef('p1', 'mentor-1'),
        ).resolves.toBeNull();
      }
    });

    it('drops an id that does not exist', async () => {
      const { service } = serviceWith(null);
      await expect(service.resolveStoryRef('nope', 'mentor-1')).resolves.toBeNull();
    });
  });

  describe('history', () => {
    function row(id: string, storyPostId: string | null) {
      return {
        id,
        channelId: 'c1',
        senderId: 'u1',
        text: 'hi',
        clientMessageId: null,
        storyPostId,
        storyReaction: storyPostId ? 'LOVED' : null,
        createdAt: new Date(),
      };
    }

    it('shows the story while it is up and "unavailable" after', async () => {
      const gone = liveStory({
        id: 'p2',
        createdAt: new Date(Date.now() - 30 * hour),
      });
      const { service, prisma } = serviceWith(null, [liveStory(), gone]);
      (prisma.chatMessage.findMany as jest.Mock).mockResolvedValue([
        row('m3', null),
        row('m2', 'p2'),
        row('m1', 'p1'),
      ]);
      const page = await service.listMessages('c1');
      const byId = Object.fromEntries(page.messages.map((m) => [m.id, m]));
      expect(byId.m1.story).toEqual({
        postId: 'p1',
        available: true,
        text: 'A day on campus',
        theme: 3,
      });
      expect(byId.m1.storyReaction).toBe('LOVED');
      expect(byId.m2.story).toEqual({
        postId: 'p2',
        available: false,
        text: null,
        theme: null,
      });
      expect(byId.m3.story).toBeNull();
      expect(byId.m3.storyReaction).toBeNull();
    });

    it('says "unavailable" for a story whose post is gone entirely', async () => {
      const { service, prisma } = serviceWith(null, []);
      (prisma.chatMessage.findMany as jest.Mock).mockResolvedValue([
        row('m1', 'deleted-post'),
      ]);
      const page = await service.listMessages('c1');
      expect(page.messages[0].story?.available).toBe(false);
    });
  });
});
