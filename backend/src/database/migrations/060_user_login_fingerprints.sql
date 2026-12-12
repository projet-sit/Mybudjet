-- Short-lived, one-way login history used only to label a known-new IP/device.
-- Raw IP addresses and user-agent strings are not stored in this table.
CREATE TABLE IF NOT EXISTS user_login_fingerprints (
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  fingerprint_type VARCHAR(16) NOT NULL CHECK (fingerprint_type IN ('ip', 'device')),
  fingerprint_hash CHAR(64) NOT NULL,
  observed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (user_id, fingerprint_type)
);

CREATE INDEX IF NOT EXISTS idx_user_login_fingerprints_expiry
  ON user_login_fingerprints (expires_at);
