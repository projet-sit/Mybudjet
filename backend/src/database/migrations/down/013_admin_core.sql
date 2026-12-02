-- Manual rollback for 013_admin_core.sql.
-- Never put this file in the migrations root: migrate.js applies every root *.sql.
-- Review retention requirements and take a database backup before running.

DROP TRIGGER IF EXISTS trg_admin_audit_log_no_truncate ON admin_audit_log;
DROP TRIGGER IF EXISTS trg_admin_audit_log_no_update_delete ON admin_audit_log;
DROP FUNCTION IF EXISTS reject_admin_audit_log_mutation();

DROP TABLE IF EXISTS admin_auth_challenges;
DROP TABLE IF EXISTS admin_login_attempts;
DROP TABLE IF EXISTS admin_sessions;
DROP TABLE IF EXISTS admin_audit_log;
DROP TABLE IF EXISTS admins;
