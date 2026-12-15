import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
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

/**
 * Highest saved theme number. The app packs the card theme (0..9), the
 * author's text colour (0..7) and the card font (0..4) into one number:
 * theme + 10 x colour + 80 x font, so 80 x 5 - 1. Older posts saved themes 0..6
 * with no colour or font, which read the same.
 */
export const MAX_THEME = 399;

/**
 * Text sizes a post can save: the old S / M / L, or a level 0..9 from the size
 * bar. Words with their own size or bold are wrapped in invisible private-use
 * characters inside the text (U+E000..U+E01F); they are formatting, so they
 * count toward neither the visible length nor the word check.
 */
export const POST_SIZES = ['S', 'M', 'L', '0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

/** Visible characters in a post (the *highlight* stars don't count). */
export const MAX_POST_CHARS = 280;
export const MAX_COMMENT_CHARS = 150;

/** Polls: 2 to 4 options of up to 40 characters, open for 1, 3 or 7 days. */
export const POLL_MIN_OPTIONS = 2;
export const POLL_MAX_OPTIONS = 4;
export const POLL_OPTION_MAX_CHARS = 40;
export const POLL_DAYS = [1, 3, 7];
export const POLL_DEFAULT_DAYS = 7;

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
  @IsIn(POST_SIZES)
  size?: string;

  @IsOptional()
  @IsBoolean()
  bold?: boolean;

  /** POLL posts only: the choices (2 to 4). */
  @IsOptional()
  @IsArray()
  @ArrayMinSize(POLL_MIN_OPTIONS)
  @ArrayMaxSize(POLL_MAX_OPTIONS)
  @IsString({ each: true })
  @Length(1, POLL_OPTION_MAX_CHARS, { each: true })
  options?: string[];

  /** POLL posts only: days until voting closes (1, 3 or 7; default 7). */
  @IsOptional()
  @IsInt()
  @IsIn(POLL_DAYS)
  pollDays?: number;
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
  @IsIn(POST_SIZES)
  size?: string;

  @IsOptional()
  @IsBoolean()
  bold?: boolean;

  /** POLL posts only, and only while nobody has voted yet. */
  @IsOptional()
  @IsArray()
  @ArrayMinSize(POLL_MIN_OPTIONS)
  @ArrayMaxSize(POLL_MAX_OPTIONS)
  @IsString({ each: true })
  @Length(1, POLL_OPTION_MAX_CHARS, { each: true })
  options?: string[];
}

export class VoteCommunityPollDto {
  @IsUUID()
  optionId!: string;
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

  /** Set to reply to a comment (replies are one level deep). */
  @IsOptional()
  @IsUUID()
  parentId?: string;
}

/** Admin: add a word to block, or clear a built-in word as a false alarm. */
export class CommunityWordRuleDto {
  /** One word, letters only (any script), 2 to 40 characters. */
  @IsString()
  @Length(2, 40)
  word!: string;

  @IsIn(['BLOCK', 'ALLOW'])
  kind!: 'BLOCK' | 'ALLOW';
}

export class CommunityCheckTextDto {
  @IsString()
  @Length(1, 2000)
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
