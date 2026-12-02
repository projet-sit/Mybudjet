-- Manual rollback for 014_admin_user_controls.sql.
-- No user or company records are deleted; only platform-admin metadata is removed.

DROP INDEX IF EXISTS idx_enterprise_profiles_name_lower;
DROP INDEX IF EXISTS idx_enterprise_profiles_admin_status_created;
ALTER TABLE enterprise_profiles
  DROP COLUMN IF EXISTS country_code,
  DROP COLUMN IF EXISTS sector,
  DROP COLUMN IF EXISTS suspended_at,
  DROP COLUMN IF EXISTS admin_status;

DROP INDEX IF EXISTS idx_users_last_activity;
DROP INDEX IF EXISTS idx_users_name_prefix;
DROP INDEX IF EXISTS idx_users_email_prefix;
DROP INDEX IF EXISTS idx_users_admin_status_created;
ALTER TABLE users
  DROP COLUMN IF EXISTS last_device,
  DROP COLUMN IF EXISTS last_app_version,
  DROP COLUMN IF EXISTS language,
  DROP COLUMN IF EXISTS country_code,
  DROP COLUMN IF EXISTS last_login_at,
  DROP COLUMN IF EXISTS last_activity_at,
  DROP COLUMN IF EXISTS session_version,
  DROP COLUMN IF EXISTS admin_status;
