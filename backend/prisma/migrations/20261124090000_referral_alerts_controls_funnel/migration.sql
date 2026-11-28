-- UNI-43: referrer alerts, invited-mentor reminder, admin cancel, monthly limit status, link funnel.
-- Additive only. (Adding two enum values in one migration needs PostgreSQL 12+; Supabase is newer.)
-- CreateEnum
CREATE TYPE "ReferralLinkEventKind" AS ENUM ('VIEW', 'STORE_CLICK');

-- AlterEnum


ALTER TYPE "ReferralStatus" ADD VALUE 'LIMIT_REACHED';
ALTER TYPE "ReferralStatus" ADD VALUE 'CANCELLED';

-- AlterTable
ALTER TABLE "referrals" ADD COLUMN     "cancel_note" VARCHAR(500),
ADD COLUMN     "cancelled_at" TIMESTAMPTZ,
ADD COLUMN     "cancelled_by" TEXT,
ADD COLUMN     "id_sent_notified_at" TIMESTAMPTZ,
ADD COLUMN     "nudged_at" TIMESTAMPTZ;

-- CreateTable
CREATE TABLE "referral_link_events" (
    "id" TEXT NOT NULL,
    "code" VARCHAR(12) NOT NULL,
    "kind" "ReferralLinkEventKind" NOT NULL,
    "platform" VARCHAR(16),
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "referral_link_events_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "referral_link_events_code_kind_idx" ON "referral_link_events"("code", "kind");

-- CreateIndex
CREATE INDEX "referral_link_events_created_at_idx" ON "referral_link_events"("created_at");


ALTER TABLE "referral_link_events" ENABLE ROW LEVEL SECURITY;
