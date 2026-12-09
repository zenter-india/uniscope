import { Controller, Get, Header, Query, UseGuards } from '@nestjs/common';
import { UserRole } from '@prisma/client';
import { Roles } from '../../auth/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../../auth/guards/roles.guard.js';
import { InsightsQueryDto } from './dto/insights-query.dto.js';
import { InsightsService } from './insights.service.js';

/** ADMIN-only, read-only chat and call rankings for the admin Insights page. */
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles(UserRole.ADMIN)
@Controller('admin/insights')
export class InsightsController {
  constructor(private readonly insights: InsightsService) {}

  /** The mentors people ask most. */
  @Get('mentors')
  mentors(@Query() query: InsightsQueryDto) {
    return this.insights.mentors(query);
  }

  @Header('Content-Type', 'text/csv; charset=utf-8')
  @Header(
    'Content-Disposition',
    'attachment; filename="uniscope-most-contacted-mentors.csv"',
  )
  @Get('mentors/export')
  exportMentors(@Query() query: InsightsQueryDto) {
    return this.insights.exportMentorsCsv(query);
  }

  /** The people who start the most chats or calls. */
  @Get('aspirants')
  aspirants(@Query() query: InsightsQueryDto) {
    return this.insights.aspirants(query);
  }

  @Header('Content-Type', 'text/csv; charset=utf-8')
  @Header(
    'Content-Disposition',
    'attachment; filename="uniscope-chat-and-call-starters.csv"',
  )
  @Get('aspirants/export')
  exportAspirants(@Query() query: InsightsQueryDto) {
    return this.insights.exportAspirantsCsv(query);
  }
}
