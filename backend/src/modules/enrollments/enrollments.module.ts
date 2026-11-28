import { Module } from '@nestjs/common';
import { SlackNotifierModule } from '../../common/slack/slack-notifier.module.js';
import { PrismaModule } from '../../database/prisma/prisma.module.js';
import { NotificationsModule } from '../notifications/notifications.module.js';
import { ProfileOptionsModule } from '../profile-options/profile-options.module.js';
import { ReferralsModule } from '../referrals/referrals.module.js';
import { UniversitiesModule } from '../universities/universities.module.js';
import { UsersModule } from '../users/users.module.js';
import { EnrollmentsController } from './enrollments.controller.js';
import { EnrollmentsService } from './enrollments.service.js';

/**
 * EnrollmentsModule captures pre-registrations from the public marketing site
 * (`web/`) into the standalone EnrollmentLead table — people who have shown
 * interest but have no account yet — and gives admins the queue, CSV export
 * and convert-to-account linkage on top of it. SupabaseModule is @Global(), so
 * the college-ID upload path needs no explicit import here.
 */
@Module({
  imports: [
    PrismaModule,
    SlackNotifierModule,
    UsersModule,
    NotificationsModule,
    UniversitiesModule,
    ProfileOptionsModule,
    ReferralsModule,
  ],
  controllers: [EnrollmentsController],
  providers: [EnrollmentsService],
  exports: [EnrollmentsService],
})
export class EnrollmentsModule {}
