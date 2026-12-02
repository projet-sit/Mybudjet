-- Platform admin status and privacy-preserving usage metadata.
-- Existing user tokens remain valid with session_version=0 until an admin
-- suspends the account or revokes all sessions.

ALTER TABLE users
  ADD COLUMN IF NOT EXISTS admin_status VARCHAR(16) NOT NULL DEFAULT 'actif'
    CHECK (admin_status IN ('actif','suspendu')),
  ADD COLUMN IF NOT EXISTS session_version INTEGER NOT NULL DEFAULT 0
    CHECK (session_version >= 0),
  ADD COLUMN IF NOT EXISTS last_activity_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS last_login_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS country_code VARCHAR(2),
  ADD COLUMN IF NOT EXISTS language VARCHAR(2),
  ADD COLUMN IF NOT EXISTS last_app_version VARCHAR(32),
  ADD COLUMN IF NOT EXISTS last_device VARCHAR(160);

CREATE INDEX IF NOT EXISTS idx_users_admin_status_created
  ON users (admin_status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_users_last_activity
  ON users (last_activity_at DESC NULLS LAST);
CREATE INDEX IF NOT EXISTS idx_users_email_prefix
  ON users (lower(email) text_pattern_ops);
CREATE INDEX IF NOT EXISTS idx_users_name_prefix
  ON users (lower(display_name) text_pattern_ops);

ALTER TABLE enterprise_profiles
  ADD COLUMN IF NOT EXISTS admin_status VARCHAR(16) NOT NULL DEFAULT 'actif'
    CHECK (admin_status IN ('actif','suspendu')),
  ADD COLUMN IF NOT EXISTS suspended_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS sector VARCHAR(120),
  ADD COLUMN IF NOT EXISTS country_code VARCHAR(2);

CREATE INDEX IF NOT EXISTS idx_enterprise_profiles_admin_status_created
  ON enterprise_profiles (admin_status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_enterprise_profiles_name_lower
  ON enterprise_profiles (lower(name) text_pattern_ops);
