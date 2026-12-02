import { Module } from '@nestjs/common';
import { PrismaModule } from '../../database/prisma/prisma.module.js';
import { NotificationsModule } from '../notifications/notifications.module.js';
import { SettingsModule } from '../settings/settings.module.js';
import { RemindersService } from './reminders.service.js';

/** Timed reminders for unread chat messages and unanswered call requests —
 * see RemindersService. The timings are admin-tunable via SettingsModule. */
@Module({
  imports: [PrismaModule, NotificationsModule, SettingsModule],
  providers: [RemindersService],
})
export class RemindersModule {}
