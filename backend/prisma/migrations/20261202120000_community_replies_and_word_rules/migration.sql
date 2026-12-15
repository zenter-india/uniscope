-- UNI-41: replies on community comments, and admin-editable abusive-word
-- rules. Additive only: one nullable column and one new table.

-- CreateEnum
CREATE TYPE "CommunityWordKind" AS ENUM ('BLOCK', 'ALLOW');

-- AlterTable
ALTER TABLE "community_comments" ADD COLUMN     "parent_id" TEXT;

-- CreateTable
CREATE TABLE "community_word_rules" (
    "word" VARCHAR(40) NOT NULL,
    "kind" "CommunityWordKind" NOT NULL,
    "created_by" TEXT,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "community_word_rules_pkey" PRIMARY KEY ("word")
);

-- CreateIndex
CREATE INDEX "community_word_rules_kind_idx" ON "community_word_rules"("kind");

-- CreateIndex
CREATE INDEX "community_comments_parent_id_idx" ON "community_comments"("parent_id");

-- AddForeignKey
ALTER TABLE "community_comments" ADD CONSTRAINT "community_comments_parent_id_fkey" FOREIGN KEY ("parent_id") REFERENCES "community_comments"("id") ON DELETE SET NULL ON UPDATE CASCADE;


-- Every other public table has RLS enabled (see 20260911140000_enable_rls_all_tables).
ALTER TABLE "community_word_rules" ENABLE ROW LEVEL SECURITY;
