-- Rollback 017 : suppression des tables du financier entreprise.
-- Les documents, profils et données personnelles ne sont pas touchés.

DROP TABLE IF EXISTS enterprise_transactions;
DROP TABLE IF EXISTS enterprise_accounts;
