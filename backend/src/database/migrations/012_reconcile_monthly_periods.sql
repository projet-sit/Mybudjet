-- Reconcile les périodes historiques avec le mois civil de chaque opération.
-- La migration 007 plaçait toutes les anciennes opérations dans une seule
-- période active ; cela faussait les budgets et les réouvertures mensuelles.
-- Les bornes utilisent le fuseau métier de l'application (Bénin, UTC+1).

-- Une période active qui ne correspond pas au mois courant devient historique.
UPDATE periods
SET status = 'archived',
    closed_at = COALESCE(closed_at, now())
WHERE status = 'active'
  AND (start_date <> date_trunc('month', (now() AT TIME ZONE 'Africa/Porto-Novo')::date)::date
       OR end_date <> (date_trunc('month', (now() AT TIME ZONE 'Africa/Porto-Novo')::date) + interval '1 month - 1 day')::date);

-- Crée les périodes archivées qui correspondent aux mois des opérations.
INSERT INTO periods (user_id, wallet_id, start_date, end_date, status)
SELECT DISTINCT
  w.user_id,
  w.id,
  date_trunc('month', t.date)::date,
  (date_trunc('month', t.date) + interval '1 month - 1 day')::date,
  'archived'
FROM wallets w
JOIN transactions t ON t.wallet_id = w.id
 AND date_trunc('month', t.date)::date <> date_trunc('month', (now() AT TIME ZONE 'Africa/Porto-Novo')::date)::date
LEFT JOIN periods p
  ON p.wallet_id = w.id
  AND p.start_date = date_trunc('month', t.date)::date
  AND p.end_date = (date_trunc('month', t.date) + interval '1 month - 1 day')::date
WHERE p.id IS NULL;

-- Garantit la période active du mois courant, y compris pour un portefeuille
-- sans aucune opération.
INSERT INTO periods (user_id, wallet_id, start_date, end_date, status)
SELECT
  w.user_id,
  w.id,
  date_trunc('month', (now() AT TIME ZONE 'Africa/Porto-Novo')::date)::date,
  (date_trunc('month', (now() AT TIME ZONE 'Africa/Porto-Novo')::date) + interval '1 month - 1 day')::date,
  'active'
FROM wallets w
LEFT JOIN periods p
  ON p.wallet_id = w.id
  AND p.start_date = date_trunc('month', (now() AT TIME ZONE 'Africa/Porto-Novo')::date)::date
  AND p.end_date = (date_trunc('month', (now() AT TIME ZONE 'Africa/Porto-Novo')::date) + interval '1 month - 1 day')::date
WHERE p.id IS NULL;

-- Réutilise une période exacte déjà archivée pour le mois courant quand elle
-- existe. Les périodes des autres mois restent archivées.
UPDATE periods
SET status = 'active', closed_at = NULL
WHERE start_date = date_trunc('month', (now() AT TIME ZONE 'Africa/Porto-Novo')::date)::date
  AND end_date = (date_trunc('month', (now() AT TIME ZONE 'Africa/Porto-Novo')::date) + interval '1 month - 1 day')::date
  AND status = 'archived';

-- Rattache chaque opération à sa période civile, sans modifier montants,
-- soldes, snapshots ou dates d'origine.
UPDATE transactions t
SET period_id = p.id
FROM periods p
WHERE p.wallet_id = t.wallet_id
  AND p.start_date = date_trunc('month', t.date)::date
  AND p.end_date = (date_trunc('month', t.date) + interval '1 month - 1 day')::date
  AND (t.period_id IS NULL OR t.period_id <> p.id);
