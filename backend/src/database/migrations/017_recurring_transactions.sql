-- MYBUDGET 017 — Opérations récurrentes (loyer, abonnements, revenus fixes)

CREATE TABLE IF NOT EXISTS recurring_transactions (
    id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id            UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    wallet_id          UUID NOT NULL REFERENCES wallets(id) ON DELETE CASCADE,
    type               VARCHAR(10) NOT NULL CHECK (type IN ('expense', 'income')),
    amount             BIGINT NOT NULL CHECK (amount > 0),
    category           VARCHAR(50) NOT NULL,
    description        VARCHAR(200),
    day_of_month       INT NOT NULL DEFAULT 1 CHECK (day_of_month >= 1 AND day_of_month <= 31),
    payment_method     VARCHAR(30),
    last_applied_month VARCHAR(7),
    active             BOOLEAN NOT NULL DEFAULT TRUE,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at         TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_recurring_wallet ON recurring_transactions (wallet_id, day_of_month ASC);
