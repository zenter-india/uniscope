-- Only one account is ever the official Uniscope account, so it is marked here
-- once instead of from an admin switch: the account named "Uniscope".
-- Data only, no schema change. Idempotent, and harmless on a database where
-- this user id does not exist (it then updates nothing).
UPDATE "users"
SET "is_official" = true
WHERE "id" = '9a049a3d-f7e5-4285-ad46-edfb4711a6e9';
