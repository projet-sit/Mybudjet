-- Additive collaborator invitations and scoped permissions for enterprise spaces.
CREATE TABLE IF NOT EXISTS enterprise_collaborators (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES enterprise_profiles(id) ON DELETE CASCADE,
  invited_by UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  name VARCHAR(100) NOT NULL,
  email VARCHAR(254) NOT NULL,
  permissions TEXT[] NOT NULL DEFAULT ARRAY['viewFinances']::text[],
  status VARCHAR(20) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'accepted', 'declined', 'revoked')),
  invited_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT (now() + interval '7 days'),
  accepted_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (email = lower(email)),
  CHECK (cardinality(permissions) > 0),
  CHECK (permissions <@ ARRAY[
    'viewFinances', 'addExpense', 'addIncome', 'createInvoice',
    'viewTransactions', 'performOperations', 'viewReports', 'manageUsers'
  ]::text[])
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_enterprise_collaborator_email
  ON enterprise_collaborators (profile_id, lower(email));
CREATE UNIQUE INDEX IF NOT EXISTS uq_enterprise_collaborator_user
  ON enterprise_collaborators (profile_id, user_id)
  WHERE user_id IS NOT NULL AND status = 'accepted';
CREATE INDEX IF NOT EXISTS idx_enterprise_collaborators_pending_email
  ON enterprise_collaborators (lower(email), expires_at)
  WHERE status = 'pending';
