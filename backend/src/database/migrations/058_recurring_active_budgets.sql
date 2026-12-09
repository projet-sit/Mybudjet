UPDATE budgets
SET is_recurring = TRUE
WHERE status = 'active'
  AND period_type IN ('weekly', 'monthly')
  AND is_recurring = FALSE;
