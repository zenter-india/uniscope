import { Transform, Type } from 'class-transformer';
import { IsBoolean, IsIn, IsInt, IsOptional, IsString, Max, MaxLength, Min } from 'class-validator';
import { MetricsQueryDto } from '../../metrics/dto/metrics-query.dto.js';

const toBool = ({ value }: { value: unknown }) =>
  value === true || value === 'true' || value === '1';

export const INSIGHT_LIMITS = [10, 20, 30, 50, 100] as const;
export const INSIGHT_SORTS = [
  'total',
  'people',
  'chats',
  'calls',
  'connected',
  'last',
] as const;

export type InsightKind = 'chat' | 'call' | 'both';
export type InsightSort = (typeof INSIGHT_SORTS)[number];

/**
 * The Insights lists: the Money page's date range plus the filters an admin
 * can pick. `from` and `to` come from MetricsQueryDto; `all=true` means every
 * request ever made.
 */
export class InsightsQueryDto extends MetricsQueryDto {
  /** Every request ever made, instead of a date range. */
  @IsOptional()
  @Transform(toBool)
  @IsBoolean()
  all?: boolean;

  /** How many people to list. */
  @IsOptional()
  @Type(() => Number)
  @IsIn(INSIGHT_LIMITS)
  limit?: (typeof INSIGHT_LIMITS)[number];

  /** Count chat requests, call requests, or both. */
  @IsOptional()
  @IsIn(['chat', 'call', 'both'])
  kind?: InsightKind;

  /** `connected` counts only requests that went ahead (the mentor accepted
   * and the chat or call started). Default: every request. */
  @IsOptional()
  @IsIn(['all', 'connected'])
  outcome?: 'all' | 'connected';

  @IsOptional()
  @IsIn(INSIGHT_SORTS)
  sort?: InsightSort;

  /** Part of the name, or of the unique ID. */
  @IsOptional()
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value,
  )
  @IsString()
  @MaxLength(80)
  q?: string;

  /** Aspirants list only: who started the request, by account type. */
  @IsOptional()
  @IsIn(['all', 'aspirant', 'mentor'])
  accountType?: 'all' | 'aspirant' | 'mentor';

  /** Leave out people with fewer requests than this. */
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(100)
  minRequests?: number;

  /** Only people we hold a mobile number for. */
  @IsOptional()
  @Transform(toBool)
  @IsBoolean()
  hasNumber?: boolean;

  /** Also list deleted, administrator and test accounts (left out by
   * default). */
  @IsOptional()
  @Transform(toBool)
  @IsBoolean()
  includeExcluded?: boolean;
}
