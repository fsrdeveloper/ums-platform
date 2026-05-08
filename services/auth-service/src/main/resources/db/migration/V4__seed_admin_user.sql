-- V4: Seed default admin user for local development
-- email: admin@ums.local  password: Admin123! (bcrypt cost 12)
-- Change immediately in any real environment.
--
-- Uses WHERE NOT EXISTS instead of ON CONFLICT because the unique index
-- is a functional index on LOWER(email) which ON CONFLICT cannot reference directly.

INSERT INTO auth.credentials (id, email, password_hash, role, status, mfa_enabled, created_at, updated_at)
SELECT
    gen_random_uuid(),
    'admin@ums.local',
    '$2a$12$LcYHMCqJFpomr7RGq5eLkuMa8vg2K6oHN3K2X1Ywh2RSa3X0VzJQa',
    'ADMIN',
    'ACTIVE',
    false,
    NOW(),
    NOW()
WHERE NOT EXISTS (
    SELECT 1 FROM auth.credentials WHERE LOWER(email) = 'admin@ums.local'
);
