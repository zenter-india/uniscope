-- Story replies and reactions in chat (UNI-41). Additive and nullable: existing
-- messages are untouched. No foreign key, so a message outlives its 24-hour
-- story.
ALTER TABLE "chat_messages" ADD COLUMN "story_post_id" TEXT;
ALTER TABLE "chat_messages" ADD COLUMN "story_reaction" VARCHAR(20);
