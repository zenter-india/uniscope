-- UNI-43: only PG mentors earn the referral reward.
-- Additive only: a new referral status for a verified mentor who is not PG.
ALTER TYPE "ReferralStatus" ADD VALUE 'NOT_ELIGIBLE';
