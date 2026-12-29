-- MYBUDGET 016 — Budgets isolés par mois (YYYY-MM)

ALTER TABLE budgets ADD COLUMN IF NOT EXISTS month VARCHAR(7);

UPDATE budgets
SET month = to_char(CURRENT_DATE, 'YYYY-MM')
WHERE month IS NULL;

ALTER TABLE budgets
  ALTER COLUMN month SET NOT NULL,
  ALTER COLUMN month SET DEFAULT to_char(CURRENT_DATE, 'YYYY-MM');

ALTER TABLE budgets DROP CONSTRAINT IF EXISTS budgets_wallet_id_category_key;

CREATE UNIQUE INDEX IF NOT EXISTS uq_budgets_wallet_category_month
  ON budgets (wallet_id, category, month);

CREATE INDEX IF NOT EXISTS idx_budgets_wallet_month
  ON budgets (wallet_id, month);
