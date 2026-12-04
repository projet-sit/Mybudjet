-- Annulation de 016_space_selection.sql (additif : suppression des colonnes
-- et tables créées). Les données de l'espace entreprise existantes sont
-- conservées ; seuls les marqueurs d'essai et la table des collaborateurs
-- sont retirés.

DROP TABLE IF EXISTS enterprise_members;
ALTER TABLE enterprise_profiles DROP COLUMN IF EXISTS subscription_status;
ALTER TABLE enterprise_profiles DROP COLUMN IF EXISTS trial_ends_at;
ALTER TABLE enterprise_profiles DROP COLUMN IF EXISTS trial_started_at;
ALTER TABLE enterprise_profiles DROP COLUMN IF EXISTS company_size;
ALTER TABLE users DROP COLUMN IF EXISTS last_space;
