import { ForbiddenException } from '@nestjs/common';
import type { PrismaService } from '../../database/prisma/prisma.service.js';

export const OFFICIAL_ACCOUNT_CODE = 'OFFICIAL_ACCOUNT';
export const OFFICIAL_ACCOUNT_MESSAGE =
  'The official Uniscope account cannot take part in calls or chats.';

/** The official Uniscope account (users.is_official, set by an admin) uses the
 * app like a normal user but never talks to anyone: no calls and no chats,
 * started by it or with it. Reading and browsing stay available. */
export async function assertNotOfficial(
  prisma: Pick<PrismaService, 'user'>,
  ...userIds: string[]
): Promise<void> {
  const official = await prisma.user.findFirst({
    where: { id: { in: userIds }, isOfficial: true },
    select: { id: true },
  });
  if (official) {
    throw new ForbiddenException({
      statusCode: 403,
      error: 'Forbidden',
      code: OFFICIAL_ACCOUNT_CODE,
      message: OFFICIAL_ACCOUNT_MESSAGE,
    });
  }
}
