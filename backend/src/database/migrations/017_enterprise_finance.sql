-- 017 : financier de l'espace entreprise — comptes professionnels et
--        transactions (revenus / dépenses) strictement isolés de l'espace
--        personnel (tables dédiées, rattachées au profil d'entreprise).
-- Ajoutatif uniquement : aucune table existante n'est modifiée ni supprimée.
-- Montants en BIGINT entiers (jamais de flottants), comme partout ailleurs.

-- Comptes pro (caisse, banque, mobile money…) de l'entreprise.
CREATE TABLE IF NOT EXISTS enterprise_accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES enterprise_profiles(id) ON DELETE CASCADE,
  name VARCHAR(100) NOT NULL,
  initial_amount BIGINT NOT NULL DEFAULT 0 CHECK (initial_amount >= 0),
  balance BIGINT NOT NULL DEFAULT 0 CHECK (balance >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_enterprise_accounts_profile
  ON enterprise_accounts (profile_id);

-- Transactions pro : revenus et dépenses rattachés à un compte.
-- document_id : lien optionnel vers la facture encaissée (paiement pro).
CREATE TABLE IF NOT EXISTS enterprise_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES enterprise_profiles(id) ON DELETE CASCADE,
  account_id UUID NOT NULL REFERENCES enterprise_accounts(id) ON DELETE CASCADE,
  type VARCHAR(10) NOT NULL CHECK (type IN ('income', 'expense')),
  amount_xof BIGINT NOT NULL CHECK (amount_xof > 0),
  label VARCHAR(180) NOT NULL,
  category VARCHAR(80) NOT NULL DEFAULT '',
  occurred_on DATE NOT NULL DEFAULT CURRENT_DATE,
  document_id UUID REFERENCES enterprise_documents(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_enterprise_transactions_profile_date
  ON enterprise_transactions (profile_id, occurred_on DESC);

CREATE INDEX IF NOT EXISTS idx_enterprise_transactions_account
  ON enterprise_transactions (account_id);
