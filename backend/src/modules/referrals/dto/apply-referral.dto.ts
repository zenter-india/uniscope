import { Transform } from 'class-transformer';
import { IsString, Matches } from 'class-validator';

/** A referral code is the referrer's uniqueId: A/M + 11 digits. */
export const REFERRAL_CODE_PATTERN = /^[AM]\d{11}$/;

export function normalizeReferralCode(raw: unknown): string {
  return typeof raw === 'string' ? raw.replace(/\s/g, '').toUpperCase() : '';
}

export class ApplyReferralDto {
  @Transform(({ value }) => normalizeReferralCode(value))
  @IsString()
  @Matches(REFERRAL_CODE_PATTERN, {
    message:
      "That doesn't look like a Uniscope code. It's 12 characters, like M11260000001.",
  })
  code!: string;
}
