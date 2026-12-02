-- UNI-43 Refer & Earn: referrals table + REFERRAL_REWARD ledger type.
-- CreateEnum
CREATE TYPE "ReferralStatus" AS ENUM ('PENDING', 'ON_HOLD', 'REWARDED');

-- AlterEnum
ALTER TYPE "LedgerEntryType" ADD VALUE 'REFERRAL_REWARD';

-- CreateTable
CREATE TABLE "referrals" (
    "id" TEXT NOT NULL,
    "referrer_id" TEXT NOT NULL,
    "invitee_id" TEXT NOT NULL,
    "code" VARCHAR(12) NOT NULL,
    "status" "ReferralStatus" NOT NULL DEFAULT 'PENDING',
    "reward_minor" INTEGER,
    "rewarded_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "referrals_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "referrals_invitee_id_key" ON "referrals"("invitee_id");

-- CreateIndex
CREATE INDEX "referrals_referrer_id_created_at_idx" ON "referrals"("referrer_id", "created_at");

-- AddForeignKey
ALTER TABLE "referrals" ADD CONSTRAINT "referrals_referrer_id_fkey" FOREIGN KEY ("referrer_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "referrals" ADD CONSTRAINT "referrals_invitee_id_fkey" FOREIGN KEY ("invitee_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;


-- Match every other table: RLS on, no policies (backend uses the service role).
ALTER TABLE "referrals" ENABLE ROW LEVEL SECURITY;
