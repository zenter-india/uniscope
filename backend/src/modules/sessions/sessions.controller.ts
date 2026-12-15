import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { UserRole } from '@prisma/client';
import { CurrentUser } from '../../auth/decorators/current-user.decorator.js';
import type { JwtPayload } from '../../auth/decorators/current-user.decorator.js';
import { Roles } from '../../auth/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../../auth/guards/roles.guard.js';
import { AcceptSessionDto } from './dto/accept-session.dto.js';
import { BulkForceEndSessionsDto } from './dto/bulk-force-end-sessions.dto.js';
import { CreateSessionDto } from './dto/create-session.dto.js';
import { ListSessionsAdminDto } from './dto/list-sessions-admin.dto.js';
import { ListSessionsDto } from './dto/list-sessions.dto.js';
import { RescheduleSessionDto } from './dto/reschedule-session.dto.js';
import { SessionsService } from './sessions.service.js';

/**
 * Booking request/response/cancel legs of the session lifecycle. The
 * connect/bill/end legs are driven by provider webhooks and a billing job,
 * not by client-callable endpoints — see SessionsService for why.
 */
@UseGuards(JwtAuthGuard)
@Controller('sessions')
export class SessionsController {
  constructor(private readonly sessionsService: SessionsService) {}

  // ── ADMIN session browser ──────────────────────────────────────────────
  // Declared before the party-scoped `@Get(':id')` so `/sessions/admin/...`
  // (3 path segments) is unambiguous, and `admin/all` before `admin/:id`.

  @UseGuards(RolesGuard)
  @Roles(UserRole.ADMIN)
  @Get('admin/all')
  listAdmin(@Query() query: ListSessionsAdminDto) {
    return this.sessionsService.findAllAdmin(query);
  }

  @UseGuards(RolesGuard)
  @Roles(UserRole.ADMIN)
  @Get('admin/:id')
  detailAdmin(@Param('id') id: string) {
    return this.sessionsService.findByIdAdmin(id);
  }

  @UseGuards(RolesGuard)
  @Roles(UserRole.ADMIN)
  @Get('admin/:id/messages')
  messagesAdmin(@Param('id') id: string, @Query('before') before?: string) {
    return this.sessionsService.findMessagesAdmin(id, before);
  }

  @UseGuards(RolesGuard)
  @Roles(UserRole.ADMIN)
  @Post('admin/:id/force-end')
  @HttpCode(HttpStatus.OK)
  forceEndAdmin(@Param('id') id: string) {
    return this.sessionsService.forceEndAdmin(id);
  }

  /** ADMIN bulk force-end — see SessionsService.bulkForceEndAdmin. POST, not
   * PATCH, matching the single-session route above; no collision with
   * `admin/:id` (also 2 segments) since the HTTP methods differ. */
  @UseGuards(RolesGuard)
  @Roles(UserRole.ADMIN)
  @Post('admin/bulk-force-end')
  @HttpCode(HttpStatus.OK)
  bulkForceEndAdmin(@Body() dto: BulkForceEndSessionsDto) {
    return this.sessionsService.bulkForceEndAdmin(dto.ids);
  }

  // ── party-facing endpoints ─────────────────────────────────────────────

  @Post()
  create(@CurrentUser() user: JwtPayload, @Body() dto: CreateSessionDto) {
    return this.sessionsService.create(user.sub, dto);
  }

  /** Mentor-initiated chat with a student they already share a session with
   * — find-or-create the CHAT thread. See SessionsService.startChatWithStudent. */
  @Post('chat-with/:aspirantId')
  @HttpCode(HttpStatus.OK)
  startChatWithStudent(
    @CurrentUser() user: JwtPayload,
    @Param('aspirantId') aspirantId: string,
  ) {
    return this.sessionsService.startChatWithStudent(user.sub, aspirantId);
  }

  /** People search for the official Uniscope account's "New message" screen.
   * Official account only (403 for everyone else). Two segments, so it can't
   * collide with `@Get(':id')` below. */
  @Get('official/users')
  searchUsersForOfficial(
    @CurrentUser() user: JwtPayload,
    @Query('q') q?: string,
  ) {
    return this.sessionsService.searchUsersForOfficial(user.sub, q ?? '');
  }

  @Get()
  list(@CurrentUser() user: JwtPayload, @Query() query: ListSessionsDto) {
    return this.sessionsService.findAll(user.sub, query);
  }

  @Get(':id')
  detail(@CurrentUser() user: JwtPayload, @Param('id') id: string) {
    return this.sessionsService.findById(id, user.sub);
  }

  @Post(':id/accept')
  @HttpCode(HttpStatus.OK)
  accept(
    @CurrentUser() user: JwtPayload,
    @Param('id') id: string,
    @Body() dto: AcceptSessionDto,
  ) {
    return this.sessionsService.accept(id, user.sub, dto);
  }

  @Post(':id/reject')
  @HttpCode(HttpStatus.OK)
  reject(@CurrentUser() user: JwtPayload, @Param('id') id: string) {
    return this.sessionsService.reject(id, user.sub);
  }

  @Post(':id/cancel')
  @HttpCode(HttpStatus.OK)
  cancel(@CurrentUser() user: JwtPayload, @Param('id') id: string) {
    return this.sessionsService.cancel(id, user.sub);
  }

  /** Either party may move an already-confirmed call to a new 30-min slot.
   * See SessionsService.reschedule's own doc comment for the full design. */
  @Patch(':id/reschedule')
  @HttpCode(HttpStatus.OK)
  reschedule(
    @CurrentUser() user: JwtPayload,
    @Param('id') id: string,
    @Body() dto: RescheduleSessionDto,
  ) {
    return this.sessionsService.reschedule(id, user.sub, dto);
  }

  /** Agora RTC token for an AUDIO_CALL session — either party, once
   * ACCEPTED (or already IN_PROGRESS, for a token refresh mid-call). */
  @Get(':id/call/token')
  getCallToken(@CurrentUser() user: JwtPayload, @Param('id') id: string) {
    return this.sessionsService.getCallCredentials(id, user.sub);
  }

  /** Dual-client connect confirmation — see SessionsService.confirmJoined.
   * Billing settles once BOTH parties have called this. */
  @Post(':id/call/joined')
  @HttpCode(HttpStatus.OK)
  confirmJoined(@CurrentUser() user: JwtPayload, @Param('id') id: string) {
    return this.sessionsService.confirmJoined(id, user.sub);
  }

  /** Aspirant-only: bill +6 min (the shortest slot) and keep the call going. */
  @Post(':id/call/extend')
  @HttpCode(HttpStatus.OK)
  extendCall(@CurrentUser() user: JwtPayload, @Param('id') id: string) {
    return this.sessionsService.extendCall(id, user.sub);
  }

  /** Either party ends the call. No additional billing — see
   * SessionsService.endCall. */
  @Post(':id/call/end')
  @HttpCode(HttpStatus.OK)
  endCall(
    @CurrentUser() user: JwtPayload,
    @Param('id') id: string,
    @Body('endReason') endReason?: string,
  ) {
    return this.sessionsService.endCall(id, user.sub, endReason);
  }
}
