-- MYBUDGET 021 — Budgets par périodes (semaine, mois, personnalisé) et récurrence

ALTER TABLE budgets
  DROP CONSTRAINT IF EXISTS budgets_wallet_id_category_key;

ALTER TABLE budgets
  ADD COLUMN IF NOT EXISTS period_type VARCHAR(20) NOT NULL DEFAULT 'monthly'
    CHECK (period_type IN ('weekly', 'monthly', 'custom')),
  ADD COLUMN IF NOT EXISTS start_date DATE,
  ADD COLUMN IF NOT EXISTS end_date DATE,
  ADD COLUMN IF NOT EXISTS status VARCHAR(20) NOT NULL DEFAULT 'active'
    CHECK (status IN ('active', 'archived')),
  ADD COLUMN IF NOT EXISTS is_recurring BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS carry_over BOOLEAN NOT NULL DEFAULT false;

-- Backfill des budgets existants sur le mois courant
UPDATE budgets
SET
  start_date = COALESCE(start_date, date_trunc('month', CURRENT_DATE)::date),
  end_date = COALESCE(end_date, (date_trunc('month', CURRENT_DATE) + INTERVAL '1 month - 1 day')::date),
  period_type = COALESCE(NULLIF(period_type, ''), 'monthly')
WHERE start_date IS NULL OR end_date IS NULL;

CREATE INDEX IF NOT EXISTS idx_budgets_wallet_period
  ON budgets (wallet_id, period_type, start_date, end_date)
  WHERE status = 'active';
