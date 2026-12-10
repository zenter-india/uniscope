import { ForbiddenException } from '@nestjs/common';
import type { PrismaService } from '../../database/prisma/prisma.service.js';

export const OFFICIAL_ACCOUNT_CODE = 'OFFICIAL_ACCOUNT';
export const OFFICIAL_ACCOUNT_MESSAGE =
  'The official Uniscope account only chats: it cannot take calls, and only it can start a chat.';

/** The official Uniscope account (users.is_official, set by an admin) is
 * chat only. It may start a chat with any user (SessionsService.
 * startChatWithStudent) and both sides can then message in that chat, but it
 * never takes part in calls, and nobody can start a chat with it or book it.
 * This guard sits on the paths that create a booking (POST /sessions): any
 * booking, call or chat, that has the official account on either side is
 * refused. Reading and browsing stay available. */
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
