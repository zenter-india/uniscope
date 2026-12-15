-- UNI-41: more reactions on community posts (press and hold to choose).
-- HELPFUL stays the default "Spark". Additive only: three enum values.

-- AlterEnum
ALTER TYPE "CommunityReaction" ADD VALUE 'INSIGHTFUL';
ALTER TYPE "CommunityReaction" ADD VALUE 'SUPPORT';
ALTER TYPE "CommunityReaction" ADD VALUE 'CELEBRATE';
