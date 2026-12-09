ALTER TABLE budgets DROP CONSTRAINT IF EXISTS budgets_wallet_id_category_key;

CREATE UNIQUE INDEX IF NOT EXISTS uq_budgets_period_category
  ON budgets (wallet_id, category, period_type, start_date, end_date);
