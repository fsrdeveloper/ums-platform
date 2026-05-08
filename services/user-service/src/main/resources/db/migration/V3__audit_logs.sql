-- V3: audit_logs table
-- Stores a structured record of every significant user action.
-- Populated by Kinesis Firehose → Lambda → INSERT (local dev uses email lambda)
-- In production: Firehose delivers to OpenSearch + S3 AND this table via Lambda.

CREATE TABLE IF NOT EXISTS users.audit_logs (
    id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID        REFERENCES users.user_profiles(id) ON DELETE SET NULL,
    action      VARCHAR(100) NOT NULL,
    resource    VARCHAR(100) NOT NULL,
    resource_id VARCHAR(255),
    metadata    JSONB,
    ip_address  INET,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_audit_logs_user_occurred ON users.audit_logs (user_id, occurred_at);
CREATE INDEX idx_audit_logs_occurred      ON users.audit_logs (occurred_at);
CREATE INDEX idx_audit_logs_action        ON users.audit_logs (action);
