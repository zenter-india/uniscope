-- UNI-41: poll posts. Additive only: one enum value, one nullable column and
-- two small new tables (options, votes).

-- AlterEnum
ALTER TYPE "CommunityPostType" ADD VALUE 'POLL';

-- AlterTable
ALTER TABLE "community_posts" ADD COLUMN     "poll_ends_at" TIMESTAMPTZ;

-- CreateTable
CREATE TABLE "community_poll_options" (
    "id" TEXT NOT NULL,
    "post_id" TEXT NOT NULL,
    "text" VARCHAR(40) NOT NULL,
    "position" SMALLINT NOT NULL,

    CONSTRAINT "community_poll_options_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "community_poll_votes" (
    "post_id" TEXT NOT NULL,
    "user_id" TEXT NOT NULL,
    "option_id" TEXT NOT NULL,
    "created_at" TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ NOT NULL,

    CONSTRAINT "community_poll_votes_pkey" PRIMARY KEY ("post_id","user_id")
);

-- CreateIndex
CREATE INDEX "community_poll_options_post_id_position_idx" ON "community_poll_options"("post_id", "position");

-- CreateIndex
CREATE INDEX "community_poll_votes_option_id_idx" ON "community_poll_votes"("option_id");

-- AddForeignKey
ALTER TABLE "community_poll_options" ADD CONSTRAINT "community_poll_options_post_id_fkey" FOREIGN KEY ("post_id") REFERENCES "community_posts"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "community_poll_votes" ADD CONSTRAINT "community_poll_votes_post_id_fkey" FOREIGN KEY ("post_id") REFERENCES "community_posts"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "community_poll_votes" ADD CONSTRAINT "community_poll_votes_option_id_fkey" FOREIGN KEY ("option_id") REFERENCES "community_poll_options"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "community_poll_votes" ADD CONSTRAINT "community_poll_votes_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- Every other public table has RLS enabled (see 20260911140000_enable_rls_all_tables).
ALTER TABLE "community_poll_options" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "community_poll_votes" ENABLE ROW LEVEL SECURITY;
