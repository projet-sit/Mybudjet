-- Espace Entreprise : coordonnées, devis et factures isolés par utilisateur.
CREATE TABLE IF NOT EXISTS enterprise_profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  name VARCHAR(180) NOT NULL,
  address VARCHAR(500) NOT NULL DEFAULT '',
  phone VARCHAR(40) NOT NULL DEFAULT '',
  email VARCHAR(254) NOT NULL DEFAULT '',
  tax_id VARCHAR(100) NOT NULL DEFAULT '',
  registration_id VARCHAR(100) NOT NULL DEFAULT '',
  logo_data TEXT,
  accepted_payments JSONB NOT NULL DEFAULT '[]'::jsonb,
  accent_color VARCHAR(7) NOT NULL DEFAULT '#176B5B',
  template VARCHAR(20) NOT NULL DEFAULT 'modern' CHECK (template IN ('classic','modern','minimal')),
  document_language VARCHAR(2) NOT NULL DEFAULT 'fr' CHECK (document_language IN ('fr','en')),
  currency VARCHAR(3) NOT NULL DEFAULT 'XOF' CHECK (currency IN ('XOF','XAF')),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS enterprise_document_sequences (
  profile_id UUID NOT NULL REFERENCES enterprise_profiles(id) ON DELETE CASCADE,
  document_type VARCHAR(10) NOT NULL CHECK (document_type IN ('quote','invoice')),
  document_year INTEGER NOT NULL CHECK (document_year BETWEEN 2000 AND 2100),
  next_value INTEGER NOT NULL DEFAULT 2 CHECK (next_value > 1),
  PRIMARY KEY (profile_id, document_type, document_year)
);

CREATE TABLE IF NOT EXISTS enterprise_documents (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES enterprise_profiles(id) ON DELETE CASCADE,
  document_type VARCHAR(10) NOT NULL CHECK (document_type IN ('quote','invoice')),
  document_year INTEGER NOT NULL,
  sequence_number INTEGER NOT NULL CHECK (sequence_number > 0),
  public_number VARCHAR(32) NOT NULL,
  status VARCHAR(12) NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','sent','paid','overdue','cancelled')),
  issue_date DATE NOT NULL,
  due_date DATE,
  valid_until DATE,
  client JSONB NOT NULL,
  lines JSONB NOT NULL,
  settings JSONB NOT NULL,
  subtotal_xof BIGINT NOT NULL CHECK (subtotal_xof >= 0),
  discounts_xof BIGINT NOT NULL CHECK (discounts_xof >= 0),
  tax_xof BIGINT NOT NULL CHECK (tax_xof >= 0),
  total_xof BIGINT NOT NULL CHECK (total_xof >= 0),
  paid_xof BIGINT NOT NULL DEFAULT 0 CHECK (paid_xof >= 0),
  snapshot JSONB,
  sent_at TIMESTAMPTZ,
  paid_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (profile_id, document_type, document_year, sequence_number),
  UNIQUE (profile_id, public_number),
  CHECK (paid_xof <= total_xof),
  CHECK ((document_type = 'quote' AND valid_until IS NOT NULL AND due_date IS NULL) OR
         (document_type = 'invoice' AND due_date IS NOT NULL AND valid_until IS NULL))
);

CREATE INDEX IF NOT EXISTS idx_enterprise_documents_profile_date
  ON enterprise_documents (profile_id, issue_date DESC, created_at DESC);
