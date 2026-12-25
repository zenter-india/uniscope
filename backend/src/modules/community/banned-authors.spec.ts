import { CommunityContentStatus, CommunityPostType } from '@prisma/client';
import { CommunityService } from './community.service.js';

/** The author filter every public read of posts and comments must carry. */
const NOT_BANNED = { isBanned: false };

type Fn = jest.Mock;
/** The first argument of a mocked Prisma call, typed so lint sees no `any`. */
type FirstArg = [{ where: unknown }];

function build() {
  const prisma = {
    blockedUser: { findMany: jest.fn().mockResolvedValue([]) },
    user: {
      findFirst: jest.fn().mockResolvedValue({ id: 'm1' }),
      findUnique: jest.fn().mockResolvedValue(null),
    },
    communityPost: {
      findMany: jest.fn().mockResolvedValue([]),
      findFirst: jest.fn().mockResolvedValue(null),
    },
    communityComment: { findMany: jest.fn().mockResolvedValue([]) },
  };
  const service = new CommunityService(
    prisma as never,
    {} as never,
    {} as never,
    {} as never,
  );
  return { prisma, service };
}

const whereOf = (fn: Fn): unknown => (fn.mock.calls as FirstArg[])[0][0].where;

describe('posts and comments by banned accounts', () => {
  it('Home feed leaves out banned authors', async () => {
    const { prisma, service } = build();
    await service.listPosts('viewer', {});
    expect(whereOf(prisma.communityPost.findMany)).toMatchObject({
      status: CommunityContentStatus.VISIBLE,
      author: NOT_BANNED,
    });
  });

  it('a filtered list (one type) leaves out banned authors', async () => {
    const { prisma, service } = build();
    await service.listPosts('viewer', { type: CommunityPostType.TIP });
    expect(whereOf(prisma.communityPost.findMany)).toMatchObject({
      author: NOT_BANNED,
    });
  });

  it("a mentor's public page lists nothing for a banned mentor", async () => {
    const { prisma, service } = build();
    await service.listPosts('viewer', { authorId: 'm1' });
    expect(whereOf(prisma.user.findFirst)).toMatchObject({
      id: 'm1',
      ...NOT_BANNED,
    });
  });

  it('a single post by a banned author is not found', async () => {
    const { prisma, service } = build();
    await expect(service.getPost('viewer', 'p1')).rejects.toThrow(
      'no longer available',
    );
    expect(whereOf(prisma.communityPost.findFirst)).toMatchObject({
      id: 'p1',
      author: NOT_BANNED,
    });
  });

  it('comments and replies by a banned author are left out', async () => {
    const { prisma, service } = build();
    prisma.communityPost.findFirst.mockResolvedValue({
      id: 'p1',
      status: CommunityContentStatus.VISIBLE,
      type: CommunityPostType.TIP,
      authorId: 'a1',
    });
    await service.listComments('viewer', 'p1');
    expect(whereOf(prisma.communityComment.findMany)).toMatchObject({
      postId: 'p1',
      author: NOT_BANNED,
    });
  });
});
