-- Rollback 018 : suppression des tables et colonnes ajoutées par la migration
-- des plans d'abonnement. Les données personnelles ne sont pas touchées.

DROP TABLE IF EXISTS enterprise_subscriptions;
DROP TABLE IF EXISTS subscription_plans;

-- Colonnes ajoutées au profil d'entreprise : on les supprime sans effet de bord
-- sur les données existantes (elles sont seulement informatives).
ALTER TABLE enterprise_profiles DROP COLUMN IF EXISTS subscription_started_at;
ALTER TABLE enterprise_profiles DROP COLUMN IF EXISTS subscription_ends_at;
