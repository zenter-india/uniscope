import {
  IsBoolean,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Length,
  Max,
  MaxLength,
  Min,
  ValidateIf,
} from 'class-validator';
import {
  CommunityPostType,
  CommunityReaction,
  ReportReason,
} from '@prisma/client';

export const POST_TYPES = Object.values(CommunityPostType);
export const REACTIONS = Object.values(CommunityReaction);

/** Highest theme index the app offers (themes 0..6). */
export const MAX_THEME = 6;

/** Visible characters in a post (the *highlight* stars don't count). */
export const MAX_POST_CHARS = 280;
export const MAX_COMMENT_CHARS = 500;

export class CreateCommunityPostDto {
  @IsIn(POST_TYPES)
  type!: CommunityPostType;

  /** Raw text with *highlight* stars; visible length is checked in the service. */
  @IsString()
  @Length(1, 400)
  text!: string;

  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(MAX_THEME)
  theme?: number;

  @IsOptional()
  @IsIn(['left', 'center'])
  align?: string;

  @IsOptional()
  @IsIn(['S', 'M', 'L'])
  size?: string;

  @IsOptional()
  @IsBoolean()
  bold?: boolean;
}

export class UpdateCommunityPostDto {
  @IsOptional()
  @IsIn(POST_TYPES)
  type?: CommunityPostType;

  @IsOptional()
  @IsString()
  @Length(1, 400)
  text?: string;

  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(MAX_THEME)
  theme?: number;

  @IsOptional()
  @IsIn(['left', 'center'])
  align?: string;

  @IsOptional()
  @IsIn(['S', 'M', 'L'])
  size?: string;

  @IsOptional()
  @IsBoolean()
  bold?: boolean;
}

export class SetReactionDto {
  /** null clears the viewer's reaction. */
  @ValidateIf((o: SetReactionDto) => o.reaction !== null)
  @IsIn(REACTIONS)
  reaction!: CommunityReaction | null;
}

export class SetSavedDto {
  @IsBoolean()
  saved!: boolean;
}

export class CreateCommunityCommentDto {
  @IsString()
  @Length(1, MAX_COMMENT_CHARS)
  text!: string;
}

export class CreateCommunityReportDto {
  @IsUUID()
  postId!: string;

  /** Set when the comment, not the post, is being reported. */
  @IsOptional()
  @IsUUID()
  commentId?: string;

  @IsIn(Object.values(ReportReason))
  reason!: ReportReason;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  details?: string;
}

// ── Admin ───────────────────────────────────────────────────────────────

export class SetContentStatusDto {
  @IsIn(['VISIBLE', 'HIDDEN'])
  status!: 'VISIBLE' | 'HIDDEN';
}

export class ResolveCommunityReportDto {
  @IsIn(['OPEN', 'RESOLVED', 'DISMISSED'])
  status!: 'OPEN' | 'RESOLVED' | 'DISMISSED';

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  adminNote?: string;

  /** Also hide the reported post or comment (and close its other open reports). */
  @IsOptional()
  @IsBoolean()
  hideContent?: boolean;
}

export class CreateCommunityBanDto {
  @IsUUID()
  userId!: string;

  @IsOptional()
  @IsString()
  @MaxLength(300)
  reason?: string;
}
