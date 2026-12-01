import { Module } from '@nestjs/common';
import { PrismaModule } from '../../database/prisma/prisma.module.js';
import { AdminCommunityController } from './admin-community.controller.js';
import { CommunityController } from './community.controller.js';
import { CommunityService } from './community.service.js';

/** Home community feed (UNI-41): text-only posts, comments, reactions, saves
 * and reports, plus admin moderation. AvatarService comes from the global
 * AvatarModule. */
@Module({
  imports: [PrismaModule],
  controllers: [CommunityController, AdminCommunityController],
  providers: [CommunityService],
})
export class CommunityModule {}
