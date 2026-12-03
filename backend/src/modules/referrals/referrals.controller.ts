import {
  Body,
  Controller,
  Get,
  HttpCode,
  Param,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { CurrentUser } from '../../auth/decorators/current-user.decorator.js';
import type { JwtPayload } from '../../auth/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard.js';
import { ApplyReferralDto } from './dto/apply-referral.dto.js';
import { ReferralsService } from './referrals.service.js';

@Controller('referrals')
export class ReferralsController {
  constructor(private readonly referrals: ReferralsService) {}

  /** Everything the Refer & Earn screen needs. */
  @UseGuards(JwtAuthGuard)
  @Get('me')
  getMine(@CurrentUser() user: JwtPayload) {
    return this.referrals.getMine(user.sub);
  }

  /** Preview who a code belongs to before applying it (sign-up screen). */
  @UseGuards(JwtAuthGuard)
  @Get('check')
  check(@CurrentUser() user: JwtPayload, @Query('code') code: string) {
    return this.referrals.check(user.sub, code);
  }

  /** Record the code this user was invited with. Sign-up only: an account
   * that has gone past the profile steps is refused. */
  @UseGuards(JwtAuthGuard)
  @Post('apply')
  @HttpCode(200)
  apply(@CurrentUser() user: JwtPayload, @Body() dto: ApplyReferralDto) {
    return this.referrals.apply(user.sub, dto.code);
  }

  /** PUBLIC — the website's uniscope.in/r/CODE page ("<alias> invited you").
   * Returns only the public alias + role, never an id. Called from the
   * visitor's browser, so the per-IP limit slows anyone guessing codes. */
  @Throttle({ default: { limit: 30, ttl: 60_000 } })
  @Get('lookup/:code')
  lookup(@Param('code') code: string) {
    return this.referrals.lookupPublic(code);
  }

  /** PUBLIC — the website invite page counts a visit / a store tap. Only
   * the code, the kind and the phone type are stored. */
  @Throttle({ default: { limit: 30, ttl: 60_000 } })
  @Post('track')
  @HttpCode(204)
  async track(
    @Body() body: { code?: string; kind?: string; platform?: string },
  ) {
    await this.referrals.trackLinkEvent(
      String(body?.code ?? ''),
      String(body?.kind ?? ''),
      body?.platform,
    );
  }
}
