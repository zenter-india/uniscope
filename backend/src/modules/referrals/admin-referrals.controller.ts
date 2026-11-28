import {
  Body,
  Controller,
  Get,
  Header,
  HttpCode,
  Param,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { CurrentUser } from '../../auth/decorators/current-user.decorator.js';
import type { JwtPayload } from '../../auth/decorators/current-user.decorator.js';
import { UserRole } from '@prisma/client';
import { Roles } from '../../auth/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../../auth/guards/roles.guard.js';
import {
  ReferralsService,
  type AdminReferralFilters,
} from './referrals.service.js';

/** UNI-43 — admin panel's Referrals page. */
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles(UserRole.ADMIN)
@Controller('admin/referrals')
export class AdminReferralsController {
  constructor(private readonly referrals: ReferralsService) {}

  /** Filters: status, role (invited user's), from/to (YYYY-MM-DD), q. */
  @Get()
  list(@Query() filters: AdminReferralFilters) {
    return this.referrals.adminList(filters);
  }

  /** Same filters as the list, as a CSV download. Declared before ':id'. */
  @Get('export.csv')
  @Header('Content-Type', 'text/csv; charset=utf-8')
  exportCsv(@Query() filters: AdminReferralFilters) {
    return this.referrals.adminCsv(filters);
  }

  @Get(':id')
  detail(@Param('id') id: string) {
    return this.referrals.adminDetail(id);
  }

  /** Cancel a referral (fraud etc.). A paid reward is reversed. */
  @Post(':id/cancel')
  @HttpCode(200)
  cancel(
    @Param('id') id: string,
    @CurrentUser() admin: JwtPayload,
    @Body() body: { note?: string },
  ) {
    return this.referrals.adminCancel(id, admin.sub, String(body?.note ?? ''));
  }
}
