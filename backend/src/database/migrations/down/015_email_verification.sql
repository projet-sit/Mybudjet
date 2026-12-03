-- Keep the nullable OTP phone column: challenges created by the new app may
-- legitimately have no phone number.
DROP INDEX IF EXISTS idx_registration_otp_user;
ALTER TABLE registration_otp_challenges
  DROP COLUMN IF EXISTS user_id,
  DROP COLUMN IF EXISTS terms_accepted_at;

ALTER TABLE users
  DROP COLUMN IF EXISTS email_verified_at,
  DROP COLUMN IF EXISTS email_verified,
  DROP COLUMN IF EXISTS terms_accepted_at;
