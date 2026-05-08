-- postgres-init.sql
-- Creates the three service schemas on a single PostgreSQL instance.
-- In production each service connects to the same RDS instance
-- but writes only to its own schema. No cross-schema foreign keys.

CREATE SCHEMA IF NOT EXISTS auth;
CREATE SCHEMA IF NOT EXISTS users;
CREATE SCHEMA IF NOT EXISTS teams;

-- Grant the app user access to all schemas
GRANT ALL ON SCHEMA auth   TO ums;
GRANT ALL ON SCHEMA users  TO ums;
GRANT ALL ON SCHEMA teams  TO ums;

-- Flyway will run V1__initial_schema.sql per service on startup
-- and create the actual tables inside each schema.
