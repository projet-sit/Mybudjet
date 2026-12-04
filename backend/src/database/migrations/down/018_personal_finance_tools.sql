-- Rollback MYBUDGET 018 — retire uniquement les ajouts de la migration.
DROP TABLE IF EXISTS recurring_operations;

DROP INDEX IF EXISTS uq_tx_wallet_client;
DROP INDEX IF EXISTS idx_tx_transfer;
DROP INDEX IF EXISTS idx_tx_wallet_counterpart;

ALTER TABLE transactions DROP COLUMN IF EXISTS counterpart_wallet_id;
ALTER TABLE transactions DROP COLUMN IF EXISTS transfer_id;
ALTER TABLE transactions DROP COLUMN IF EXISTS client_id;

-- Retire les transferts éventuels puis restaure l'ancienne contrainte de type.
DELETE FROM transactions WHERE type IN ('transfer_out', 'transfer_in');
ALTER TABLE transactions DROP CONSTRAINT IF EXISTS transactions_type_check;
ALTER TABLE transactions ADD CONSTRAINT transactions_type_check
  CHECK (type IN ('expense', 'income', 'savings_deposit', 'savings_withdrawal'));

ALTER TABLE wallets DROP CONSTRAINT IF EXISTS wallets_kind_check;
ALTER TABLE wallets DROP COLUMN IF EXISTS kind;
