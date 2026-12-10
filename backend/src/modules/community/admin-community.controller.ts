import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import {
  CommunityContentStatus,
  CommunityReportStatus,
  UserRole,
} from '@prisma/client';
import { CurrentUser } from '../../auth/decorators/current-user.decorator.js';
import type { JwtPayload } from '../../auth/decorators/current-user.decorator.js';
import { Roles } from '../../auth/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../../auth/guards/roles.guard.js';
import { CommunityService } from './community.service.js';
import {
  CommunityCheckTextDto,
  CommunityWordRuleDto,
  CreateCommunityBanDto,
  ResolveCommunityReportDto,
  SetContentStatusDto,
} from './dto/community.dto.js';

/** ADMIN-only moderation of the community feed: reports, hiding posts and
 * comments, and blocking people from posting. Used by the admin panel's
 * Community page. */
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles(UserRole.ADMIN)
@Controller('admin/community')
export class AdminCommunityController {
  constructor(private readonly service: CommunityService) {}

  @Get('posts')
  posts(@Query('status') status?: string, @Query('cursor') cursor?: string) {
    const parsed =
      status === 'REPORTED'
        ? 'REPORTED'
        : Object.values(CommunityContentStatus).includes(status as CommunityContentStatus)
          ? (status as CommunityContentStatus)
          : undefined;
    return this.service.adminListPosts({ status: parsed, cursor });
  }

  @Get('posts/:id/comments')
  comments(@Param('id', ParseUUIDPipe) id: string) {
    return this.service.adminListComments(id);
  }

  @Patch('posts/:id')
  setPost(
    @CurrentUser() admin: JwtPayload,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: SetContentStatusDto,
  ) {
    return this.service.adminSetPostStatus(admin.sub, id, dto.status);
  }

  @Patch('comments/:id')
  setComment(
    @CurrentUser() admin: JwtPayload,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: SetContentStatusDto,
  ) {
    return this.service.adminSetCommentStatus(admin.sub, id, dto.status);
  }

  @Get('reports')
  reports(@Query('status') status?: string, @Query('cursor') cursor?: string) {
    const parsed = Object.values(CommunityReportStatus).includes(status as CommunityReportStatus)
      ? (status as CommunityReportStatus)
      : undefined;
    return this.service.adminListReports({ status: parsed, cursor });
  }

  @Patch('reports/:id')
  resolve(
    @CurrentUser() admin: JwtPayload,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: ResolveCommunityReportDto,
  ) {
    return this.service.adminResolveReport(admin.sub, id, dto);
  }

  @Get('bans')
  bans() {
    return this.service.adminListBans();
  }

  @Post('bans')
  ban(@CurrentUser() admin: JwtPayload, @Body() dto: CreateCommunityBanDto) {
    return this.service.adminBan(admin.sub, dto);
  }

  @Delete('bans/:userId')
  unban(@Param('userId', ParseUUIDPipe) userId: string) {
    return this.service.adminUnban(userId);
  }

  /** The built-in word list plus the words admins added or cleared. */
  @Get('words')
  words() {
    return this.service.adminListWords();
  }

  @Post('words')
  setWord(@CurrentUser() admin: JwtPayload, @Body() dto: CommunityWordRuleDto) {
    return this.service.adminSetWord(admin.sub, dto.word, dto.kind);
  }

  @Delete('words/:word')
  removeWord(@Param('word') word: string) {
    return this.service.adminRemoveWord(word);
  }

  /** Try a piece of text against the filters without posting it. */
  @Post('words/check')
  check(@Body() dto: CommunityCheckTextDto) {
    return this.service.adminCheckText(dto.text);
  }
}
