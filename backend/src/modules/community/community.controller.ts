import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Put,
  Query,
  UseGuards,
} from '@nestjs/common';
import { CommunityPostType, CommunityReaction } from '@prisma/client';
import { CurrentUser } from '../../auth/decorators/current-user.decorator.js';
import type { JwtPayload } from '../../auth/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard.js';
import { CommunityService } from './community.service.js';
import {
  CreateCommunityCommentDto,
  CreateCommunityPostDto,
  CreateCommunityReportDto,
  POST_TYPES,
  REACTIONS,
  SetReactionDto,
  SetSavedDto,
  UpdateCommunityPostDto,
  VoteCommunityPollDto,
} from './dto/community.dto.js';

/** The Home community feed for signed-in aspirants and mentors (UNI-41).
 * Moderation lives in AdminCommunityController. */
@UseGuards(JwtAuthGuard)
@Controller('community')
export class CommunityController {
  constructor(private readonly service: CommunityService) {}

  /** Whether the viewer may post (false when an admin has blocked them). */
  @Get('me')
  me(@CurrentUser() user: JwtPayload) {
    return this.service.me(user.sub);
  }

  /** The word list, so the app can warn before sending. The server still
   * checks every post and comment itself. */
  @Get('blocked-words')
  blockedWords() {
    return this.service.blockedWords();
  }

  /** What Home shows besides the feed: question of the day, and by role an
   * answer and a mentor to meet (aspirants) or waiting questions (mentors). */
  @Get('highlights')
  highlights(@CurrentUser() user: JwtPayload) {
    return this.service.highlights(user.sub);
  }

  @Get('posts')
  list(
    @CurrentUser() user: JwtPayload,
    @Query('type') type?: string,
    @Query('saved') saved?: string,
    @Query('mine') mine?: string,
    @Query('author', new ParseUUIDPipe({ optional: true })) author?: string,
    @Query('cursor') cursor?: string,
    @Query('limit') limit?: string,
  ) {
    return this.service.listPosts(user.sub, {
      authorId: author,
      type: POST_TYPES.includes(type as CommunityPostType)
        ? (type as CommunityPostType)
        : undefined,
      saved: saved === 'true',
      mine: mine === 'true',
      cursor,
      limit: limit ? Number(limit) : undefined,
    });
  }

  /** One post (opened from a notification). */
  @Get('posts/:id')
  one(@CurrentUser() user: JwtPayload, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.getPost(user.sub, id);
  }

  @Post('posts')
  create(@CurrentUser() user: JwtPayload, @Body() dto: CreateCommunityPostDto) {
    return this.service.createPost(user.sub, dto);
  }

  @Patch('posts/:id')
  update(
    @CurrentUser() user: JwtPayload,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateCommunityPostDto,
  ) {
    return this.service.updatePost(user.sub, id, dto);
  }

  @Delete('posts/:id')
  remove(@CurrentUser() user: JwtPayload, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.deletePost(user.sub, id);
  }

  @Put('posts/:id/reaction')
  react(
    @CurrentUser() user: JwtPayload,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: SetReactionDto,
  ) {
    return this.service.setReaction(user.sub, id, dto.reaction ?? null);
  }

  /** Who reacted to a post and with what (opened from the emoji summary). */
  @Get('posts/:id/reactions')
  reactions(
    @CurrentUser() user: JwtPayload,
    @Param('id', ParseUUIDPipe) id: string,
    @Query('reaction') reaction?: string,
    @Query('cursor') cursor?: string,
  ) {
    return this.service.listReactions(
      user.sub,
      id,
      REACTIONS.includes(reaction as CommunityReaction)
        ? (reaction as CommunityReaction)
        : undefined,
      cursor,
    );
  }

  /** Vote in a poll, or change the vote while the poll is open. */
  @Put('posts/:id/vote')
  vote(
    @CurrentUser() user: JwtPayload,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: VoteCommunityPollDto,
  ) {
    return this.service.votePoll(user.sub, id, dto.optionId);
  }

  @Put('posts/:id/save')
  save(
    @CurrentUser() user: JwtPayload,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: SetSavedDto,
  ) {
    return this.service.setSaved(user.sub, id, dto.saved);
  }

  @Get('posts/:id/comments')
  comments(
    @CurrentUser() user: JwtPayload,
    @Param('id', ParseUUIDPipe) id: string,
    @Query('cursor') cursor?: string,
    @Query('limit') limit?: string,
  ) {
    return this.service.listComments(user.sub, id, cursor, limit ? Number(limit) : undefined);
  }

  @Post('posts/:id/comments')
  comment(
    @CurrentUser() user: JwtPayload,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: CreateCommunityCommentDto,
  ) {
    return this.service.addComment(user.sub, id, dto);
  }

  @Delete('comments/:id')
  removeComment(@CurrentUser() user: JwtPayload, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.deleteComment(user.sub, id);
  }

  @Post('reports')
  report(@CurrentUser() user: JwtPayload, @Body() dto: CreateCommunityReportDto) {
    return this.service.report(user.sub, dto);
  }
}
