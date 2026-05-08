-- V2: Originally added first_name/last_name to auth.credentials.
-- Reverted: name and profile data belong in users.user_profiles only.
-- Auth service receives firstName/lastName at registration and passes them
-- to Kinesis (USER_REGISTERED event) for User Service to store.
-- Keeping this migration as a no-op to preserve version sequence.

-- No schema changes in this migration.
SELECT 1;
