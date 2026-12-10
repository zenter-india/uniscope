-- UNI-41: the Uniscope reaction set. Adds Guided me, Loved it and Honest take.
-- Additive only: three enum values. (Existing values keep their meaning; see
-- the comment on CommunityReaction in schema.prisma for the app names.)

-- AlterEnum
ALTER TYPE "CommunityReaction" ADD VALUE 'GUIDED';
ALTER TYPE "CommunityReaction" ADD VALUE 'LOVED';
ALTER TYPE "CommunityReaction" ADD VALUE 'HONEST';
