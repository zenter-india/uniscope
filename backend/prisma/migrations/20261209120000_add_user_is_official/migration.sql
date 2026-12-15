-- The official Uniscope account: one marker on the user, off for everyone.
-- Add-only (a new column with a default, nothing existing is read or changed),
-- so it is safe to apply while the production code, which doesn't know the
-- column, is still running against the shared database.
ALTER TABLE "users" ADD COLUMN "is_official" BOOLEAN NOT NULL DEFAULT false;
