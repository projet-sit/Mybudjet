-- Temporary signup challenges. Passwords and OTPs are stored only as hashes.
CREATE TABLE IF NOT EXISTS registration_otp_challenges (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  display_name VARCHAR(100) NOT NULL,
  email VARCHAR(255) NOT NULL,
  phone VARCHAR(20) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  code_hash CHAR(64) NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  attempts SMALLINT NOT NULL DEFAULT 0,
  resend_count SMALLINT NOT NULL DEFAULT 0,
  consumed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_sent_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_registration_otp_email_created
  ON registration_otp_challenges (email, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_registration_otp_phone_created
  ON registration_otp_challenges (phone, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_registration_otp_expiry
  ON registration_otp_challenges (expires_at);
