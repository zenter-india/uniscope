import { Controller, Get, Header, NotFoundException, Param, Res } from '@nestjs/common';
import { SkipThrottle } from '@nestjs/throttler';
import type { Response } from 'express';
import { PrismaService } from '../../database/prisma/prisma.service.js';
import { AvatarService } from './avatar.service.js';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * Draws the avatar of anyone who has no saved picture. Public and unthrottled
 * on purpose: avatars are a user's public face (the storage bucket is already
 * world-readable), and one feed screen asks for dozens at once.
 */
@SkipThrottle()
@Controller('avatars')
export class AvatarController {
  constructor(
    private readonly avatars: AvatarService,
    private readonly prisma: PrismaService,
  ) {}

  @Get(':file')
  @Header('Cache-Control', 'public, max-age=86400')
  @Header('Content-Type', 'image/svg+xml')
  async get(@Param('file') file: string, @Res() res: Response): Promise<void> {
    const userId = file.replace(/\.svg$/i, '');
    if (!UUID.test(userId)) throw new NotFoundException();
    const profile = await this.prisma.userProfile.findUnique({
      where: { userId },
      select: { avatarKey: true },
    });
    if (!profile) throw new NotFoundException();
    res.send(await this.avatars.svgFor(userId, profile.avatarKey));
  }
}
