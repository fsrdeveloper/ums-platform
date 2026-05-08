-- V3: Add role to credentials table so Auth Service can embed correct 
-- permissions in JWT without cross-service call at login time.
-- Default is MEMBER for all new registrations.
ALTER TABLE auth.credentials
    ADD COLUMN IF NOT EXISTS role VARCHAR(20) NOT NULL DEFAULT 'MEMBER';
