-- Existing accounts predate mandatory email verification and remain trusted.
ALTER TABLE users
  ADD COLUMN IF NOT EXISTS email_verified BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS email_verified_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS terms_accepted_at TIMESTAMPTZ;

UPDATE users
SET email_verified_at = COALESCE(email_verified_at, created_at)
WHERE email_verified = TRUE AND email_verified_at IS NULL;

-- New signups may keep a phone number if an older client still sends one, but
-- it is no longer required for email verification.
ALTER TABLE registration_otp_challenges
  ALTER COLUMN phone DROP NOT NULL,
  ADD COLUMN IF NOT EXISTS terms_accepted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES users(id) ON DELETE CASCADE;

CREATE INDEX IF NOT EXISTS idx_registration_otp_user ON registration_otp_challenges (user_id);
