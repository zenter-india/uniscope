import { Module } from '@nestjs/common';
import { PrismaModule } from '../../database/prisma/prisma.module.js';
import { InsightsController } from './insights.controller.js';
import { InsightsService } from './insights.service.js';

/** Read-only chat and call rankings (most contacted mentors, who starts the
 * most chats and calls) for the admin Insights page. Writes nothing. */
@Module({
  imports: [PrismaModule],
  controllers: [InsightsController],
  providers: [InsightsService],
})
export class InsightsModule {}
