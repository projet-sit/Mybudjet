-- Platform admin identity and authentication state.
-- Secrets are stored only encrypted/hashed by the application; this migration
-- intentionally contains no user or enterprise financial data.

CREATE TABLE IF NOT EXISTS admins (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email VARCHAR(254) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  role VARCHAR(24) NOT NULL
    CHECK (role IN ('super_admin', 'finance', 'support', 'lecture_seule')),
  totp_secret_encrypted TEXT,
  pending_totp_secret_encrypted TEXT,
  totp_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  backup_codes_hashes JSONB NOT NULL DEFAULT '[]'::jsonb
    CHECK (jsonb_typeof(backup_codes_hashes) = 'array'),
  status VARCHAR(16) NOT NULL DEFAULT 'actif'
    CHECK (status IN ('actif', 'suspendu')),
  failed_login_count SMALLINT NOT NULL DEFAULT 0
    CHECK (failed_login_count BETWEEN 0 AND 5),
  locked_until TIMESTAMPTZ,
  last_login_at TIMESTAMPTZ,
  last_login_ip VARCHAR(64),
  last_login_user_agent VARCHAR(512),
  last_totp_counter BIGINT,
  last_password_changed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (email = lower(btrim(email))),
  CHECK (totp_enabled = FALSE OR totp_secret_encrypted IS NOT NULL)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_admins_email_lower_unique
  ON admins (lower(email));
CREATE INDEX IF NOT EXISTS idx_admins_status_created
  ON admins (status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admins_role_status
  ON admins (role, status);

CREATE TABLE IF NOT EXISTS admin_sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  admin_id UUID NOT NULL REFERENCES admins(id) ON DELETE CASCADE,
  refresh_token_hash VARCHAR(128) NOT NULL UNIQUE,
  csrf_token_hash VARCHAR(128) NOT NULL,
  ip_address VARCHAR(64) NOT NULL DEFAULT '',
  user_agent VARCHAR(512) NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL,
  last_activity_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_totp_verified_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at TIMESTAMPTZ,
  CHECK (expires_at > created_at)
);

CREATE INDEX IF NOT EXISTS idx_admin_sessions_admin_active
  ON admin_sessions (admin_id, expires_at DESC)
  WHERE revoked_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_admin_sessions_expiry
  ON admin_sessions (expires_at);

CREATE TABLE IF NOT EXISTS admin_login_attempts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email VARCHAR(254) NOT NULL,
  ip_address VARCHAR(64) NOT NULL DEFAULT '',
  user_agent VARCHAR(512) NOT NULL DEFAULT '',
  succeeded BOOLEAN NOT NULL,
  failure_reason VARCHAR(32),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (email = lower(btrim(email)))
);

CREATE INDEX IF NOT EXISTS idx_admin_login_attempts_ip_date
  ON admin_login_attempts (ip_address, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_login_attempts_email_date
  ON admin_login_attempts (email, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_login_attempts_date
  ON admin_login_attempts (created_at DESC);

CREATE TABLE IF NOT EXISTS admin_auth_challenges (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  admin_id UUID NOT NULL REFERENCES admins(id) ON DELETE CASCADE,
  challenge_hash VARCHAR(128) NOT NULL UNIQUE,
  purpose VARCHAR(24) NOT NULL
    CHECK (purpose IN ('totp_login', 'totp_setup')),
  attempts SMALLINT NOT NULL DEFAULT 0 CHECK (attempts BETWEEN 0 AND 5),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL,
  consumed_at TIMESTAMPTZ,
  ip_address VARCHAR(64) NOT NULL DEFAULT '',
  user_agent VARCHAR(512) NOT NULL DEFAULT '',
  CHECK (expires_at > created_at)
);

CREATE INDEX IF NOT EXISTS idx_admin_auth_challenges_admin_expiry
  ON admin_auth_challenges (admin_id, expires_at DESC)
  WHERE consumed_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_admin_auth_challenges_expiry
  ON admin_auth_challenges (expires_at)
  WHERE consumed_at IS NULL;

CREATE TABLE IF NOT EXISTS admin_audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  -- Keep the actor identity immutable with the audit record; admins are suspended,
  -- never deleted while audit rows reference them.
  admin_id UUID REFERENCES admins(id) ON DELETE RESTRICT,
  action VARCHAR(100) NOT NULL,
  target_type VARCHAR(80),
  target_id VARCHAR(128),
  before_data JSONB,
  after_data JSONB,
  ip_address VARCHAR(64) NOT NULL DEFAULT '',
  user_agent VARCHAR(512) NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_admin_audit_admin_date
  ON admin_audit_log (admin_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_audit_action_date
  ON admin_audit_log (action, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_audit_target_date
  ON admin_audit_log (target_type, target_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_audit_date
  ON admin_audit_log (created_at DESC);

CREATE OR REPLACE FUNCTION reject_admin_audit_log_mutation()
RETURNS TRIGGER AS $$
BEGIN
  RAISE EXCEPTION 'admin_audit_log is append-only'
    USING ERRCODE = '55000';
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_admin_audit_log_no_update_delete ON admin_audit_log;
CREATE TRIGGER trg_admin_audit_log_no_update_delete
  BEFORE UPDATE OR DELETE ON admin_audit_log
  FOR EACH ROW EXECUTE FUNCTION reject_admin_audit_log_mutation();

DROP TRIGGER IF EXISTS trg_admin_audit_log_no_truncate ON admin_audit_log;
CREATE TRIGGER trg_admin_audit_log_no_truncate
  BEFORE TRUNCATE ON admin_audit_log
  FOR EACH STATEMENT EXECUTE FUNCTION reject_admin_audit_log_mutation();
