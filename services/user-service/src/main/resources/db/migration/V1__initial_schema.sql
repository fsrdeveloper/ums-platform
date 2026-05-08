-- V1__initial_schema.sql
-- User Service schema – owns profiles, roles, teams
-- Schema: users (isolated from auth-service schema)
-- Populated via USER_REGISTERED Kinesis event from Auth Service

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE SCHEMA IF NOT EXISTS users;

SET search_path TO users;

-- User profiles – created when USER_REGISTERED event consumed from Kinesis
-- auth_id links back to auth.credentials(id) – no FK across services (by design)
CREATE TABLE user_profiles (
    id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    auth_id    UUID         NOT NULL UNIQUE, -- auth service credential ID
    email      VARCHAR(255) NOT NULL,        -- denormalised for query convenience
    first_name VARCHAR(100) NOT NULL,
    last_name  VARCHAR(100) NOT NULL,
    phone      VARCHAR(30),
    avatar_url VARCHAR(500),
    status     VARCHAR(20)  NOT NULL DEFAULT 'ACTIVE',
    created_at TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    created_by UUID
);

CREATE UNIQUE INDEX idx_user_profiles_email   ON user_profiles (LOWER(email));
CREATE UNIQUE INDEX idx_user_profiles_auth_id ON user_profiles (auth_id);
CREATE INDEX        idx_user_profiles_status  ON user_profiles (status);

CREATE TABLE roles (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name        VARCHAR(50)  NOT NULL UNIQUE,
    description VARCHAR(255),
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE TABLE permissions (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    resource    VARCHAR(100) NOT NULL,
    action      VARCHAR(50)  NOT NULL,
    description VARCHAR(255),
    UNIQUE (resource, action)
);

CREATE TABLE user_roles (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID NOT NULL REFERENCES user_profiles(id) ON DELETE CASCADE,
    role_id     UUID NOT NULL REFERENCES roles(id)         ON DELETE CASCADE,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    assigned_by UUID,
    UNIQUE (user_id, role_id)
);

CREATE INDEX idx_user_roles_user_id ON user_roles (user_id);
CREATE INDEX idx_user_roles_role_id ON user_roles (role_id);

CREATE TABLE role_permissions (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    role_id       UUID NOT NULL REFERENCES roles(id)       ON DELETE CASCADE,
    permission_id UUID NOT NULL REFERENCES permissions(id) ON DELETE CASCADE,
    UNIQUE (role_id, permission_id)
);

-- Auto-update trigger
CREATE OR REPLACE FUNCTION users.update_updated_at()
RETURNS TRIGGER AS $$
BEGIN NEW.updated_at = NOW(); RETURN NEW; END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_user_profiles_updated_at
    BEFORE UPDATE ON user_profiles
    FOR EACH ROW EXECUTE FUNCTION users.update_updated_at();

-- Seed roles
INSERT INTO roles (id, name, description) VALUES
    (gen_random_uuid(), 'ADMIN',  'Full system access'),
    (gen_random_uuid(), 'MEMBER', 'Standard user access'),
    (gen_random_uuid(), 'VIEWER', 'Read-only access');

-- Seed permissions
INSERT INTO permissions (resource, action, description) VALUES
    ('users',  'read',   'View user profiles'),
    ('users',  'write',  'Create and update users'),
    ('users',  'delete', 'Delete users'),
    ('teams',  'read',   'View teams'),
    ('teams',  'write',  'Create and update teams'),
    ('teams',  'delete', 'Delete teams'),
    ('audit',  'read',   'View audit logs'),
    ('roles',  'assign', 'Assign roles to users');
