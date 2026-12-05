import { Module } from '@nestjs/common';
import { PrismaModule } from '../../database/prisma/prisma.module.js';
import { AdminCommunityController } from './admin-community.controller.js';
import { CommunityController } from './community.controller.js';
import { CommunityService } from './community.service.js';
import { WordListService } from './moderation/word-list.service.js';
import { NotificationsModule } from '../notifications/notifications.module.js';

/** Home community feed (UNI-41): text-only posts, polls, comments and
 * replies, reactions, saves and reports, plus admin moderation and the
 * admin-editable word list. AvatarService comes from the global
 * AvatarModule. */
@Module({
  imports: [PrismaModule, NotificationsModule],
  controllers: [CommunityController, AdminCommunityController],
  providers: [CommunityService, WordListService],
})
export class CommunityModule {}
