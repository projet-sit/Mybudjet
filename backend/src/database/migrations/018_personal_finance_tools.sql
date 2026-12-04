-- MYBUDGET 018 — Outils de finance personnelle (additif, sans perte de données)
--
-- 1. Type de compte (espèces, banque, mobile money, épargne, autre).
-- 2. Transferts entre comptes : paire atomique « transfer_out / transfer_in »,
--    jamais comptée comme revenu ni comme dépense.
-- 3. Idempotence des écritures créées hors-ligne (client_id généré par l'app).
-- 4. Opérations récurrentes / programmées (salaire, loyer, abonnements…).

-- ---------------------------------------------------------------------------
-- 1. Type de portefeuille
-- ---------------------------------------------------------------------------
ALTER TABLE wallets
  ADD COLUMN IF NOT EXISTS kind VARCHAR(20) NOT NULL DEFAULT 'cash';

ALTER TABLE wallets DROP CONSTRAINT IF EXISTS wallets_kind_check;
ALTER TABLE wallets ADD CONSTRAINT wallets_kind_check
  CHECK (kind IN ('cash', 'bank', 'mobile_money', 'savings', 'other'));

-- ---------------------------------------------------------------------------
-- 2. Transferts + idempotence
-- ---------------------------------------------------------------------------
ALTER TABLE transactions
  ADD COLUMN IF NOT EXISTS client_id VARCHAR(64),
  ADD COLUMN IF NOT EXISTS transfer_id UUID,
  ADD COLUMN IF NOT EXISTS counterpart_wallet_id UUID REFERENCES wallets(id) ON DELETE SET NULL;

-- Nouveaux types autorisés. On purge les noms de contraintes possibles.
ALTER TABLE transactions ALTER COLUMN type TYPE VARCHAR(20);
ALTER TABLE transactions DROP CONSTRAINT IF EXISTS transactions_type_check;
ALTER TABLE transactions DROP CONSTRAINT IF EXISTS transactions_constraint_1;
ALTER TABLE transactions DROP CONSTRAINT IF EXISTS transactions_type_check1;
ALTER TABLE transactions ADD CONSTRAINT transactions_type_check
  CHECK (type IN ('expense', 'income', 'savings_deposit', 'savings_withdrawal',
                  'transfer_out', 'transfer_in'));

-- Une écriture ne peut être appliquée deux fois pour un même identifiant client.
CREATE UNIQUE INDEX IF NOT EXISTS uq_tx_wallet_client
  ON transactions (wallet_id, client_id)
  WHERE client_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_tx_transfer ON transactions (transfer_id)
  WHERE transfer_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_tx_wallet_counterpart
  ON transactions (wallet_id, counterpart_wallet_id)
  WHERE counterpart_wallet_id IS NOT NULL;

-- ---------------------------------------------------------------------------
-- 3. Opérations récurrentes / programmées
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS recurring_operations (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    wallet_id       UUID NOT NULL REFERENCES wallets(id) ON DELETE CASCADE,
    type            VARCHAR(10) NOT NULL CHECK (type IN ('expense', 'income')),
    amount          BIGINT NOT NULL CHECK (amount > 0),
    category        VARCHAR(50) NOT NULL,
    category_id     UUID REFERENCES categories(id) ON DELETE SET NULL,
    description     VARCHAR(200),
    payment_method  VARCHAR(30),
    frequency       VARCHAR(10) NOT NULL
                    CHECK (frequency IN ('daily', 'weekly', 'monthly', 'yearly')),
    next_run_date   DATE NOT NULL,
    end_date        DATE,
    auto_create     BOOLEAN NOT NULL DEFAULT FALSE,
    last_run_date   DATE,
    active          BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_recurring_wallet
  ON recurring_operations (wallet_id, next_run_date)
  WHERE active = TRUE;

CREATE INDEX IF NOT EXISTS idx_recurring_user
  ON recurring_operations (user_id, next_run_date);
