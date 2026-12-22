-- Security telemetry is metadata-only: never persist request bodies, credentials,
-- access tokens, session cookies, or financial values here.
CREATE TABLE IF NOT EXISTS security_events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_type VARCHAR(64) NOT NULL,
  severity VARCHAR(16) NOT NULL CHECK (severity IN ('INFORMATION','WARNING','HIGH','CRITICAL')),
  source VARCHAR(32) NOT NULL DEFAULT 'api',
  user_id UUID,
  account_fingerprint VARCHAR(64),
  ip_address VARCHAR(64) NOT NULL DEFAULT '',
  country_code VARCHAR(2),
  user_agent VARCHAR(512) NOT NULL DEFAULT '',
  http_method VARCHAR(12) NOT NULL DEFAULT '',
  route_path VARCHAR(256) NOT NULL DEFAULT '',
  http_status SMALLINT,
  outcome VARCHAR(24) NOT NULL DEFAULT 'observed',
  details JSONB NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(details) = 'object'),
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_security_events_type_time ON security_events(event_type, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_security_events_severity_time ON security_events(severity, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_security_events_user_time ON security_events(user_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_security_events_target_ip_time ON security_events(account_fingerprint, ip_address, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_security_events_ip_time ON security_events(ip_address, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_security_events_time ON security_events(occurred_at DESC);

-- Application roles may append telemetry and read it, but cannot rewrite an
-- existing event. Retention can still delete aged rows under an explicit policy.
CREATE OR REPLACE FUNCTION reject_security_event_update() RETURNS trigger AS $$
BEGIN
  RAISE EXCEPTION 'security events are append-only';
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS security_events_append_only ON security_events;
CREATE TRIGGER security_events_append_only
BEFORE UPDATE ON security_events
FOR EACH ROW EXECUTE FUNCTION reject_security_event_update();

CREATE TABLE IF NOT EXISTS security_alert_outbox (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id UUID NOT NULL REFERENCES security_events(id) ON DELETE CASCADE,
  destination_chat_id VARCHAR(64) NOT NULL,
  message TEXT NOT NULL,
  status VARCHAR(16) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','sending','sent','failed')),
  attempt_count SMALLINT NOT NULL DEFAULT 0 CHECK (attempt_count >= 0),
  next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  lease_until TIMESTAMPTZ,
  sent_at TIMESTAMPTZ,
  last_error VARCHAR(64),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE(event_id, destination_chat_id)
);

CREATE INDEX IF NOT EXISTS idx_security_outbox_due ON security_alert_outbox(status, next_attempt_at, created_at);

CREATE TABLE IF NOT EXISTS security_ip_blocks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ip_address VARCHAR(64) NOT NULL,
  reason VARCHAR(64) NOT NULL,
  attempt_count INTEGER NOT NULL DEFAULT 0 CHECK (attempt_count >= 0),
  expires_at TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  unblocked_at TIMESTAMPTZ,
  unblocked_by UUID REFERENCES admins(id) ON DELETE RESTRICT,
  CHECK (expires_at > created_at),
  CHECK (unblocked_by IS NULL OR unblocked_at IS NOT NULL)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_security_ip_blocks_active_ip ON security_ip_blocks(ip_address) WHERE unblocked_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_security_ip_blocks_expiry ON security_ip_blocks(expires_at,unblocked_at);

CREATE TABLE IF NOT EXISTS security_admin_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  action_type VARCHAR(32) NOT NULL CHECK (action_type IN ('unblock_ip')),
  ip_address VARCHAR(64) NOT NULL,
  telegram_chat_id VARCHAR(64) NOT NULL,
  status VARCHAR(16) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','confirmed','completed','expired')),
  requested_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL,
  confirmed_at TIMESTAMPTZ,
  completed_at TIMESTAMPTZ,
  CHECK (expires_at > requested_at)
);

CREATE INDEX IF NOT EXISTS idx_security_admin_actions_pending ON security_admin_actions(status,expires_at);
