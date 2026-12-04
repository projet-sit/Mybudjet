-- 016 : sélection de l'espace (personnel / entreprise), essai gratuit de
--       14 jours, configuration étendue et collaborateurs.
-- Ajoutatif uniquement : aucune donnée existante n'est modifiée ou supprimée.
-- Remarque : pas de CHECK inline sur ADD COLUMN (incompatible avec pg-mem,
-- le harness de tests e2e) — les valeurs sont validées en couche service.

-- Dernier espace utilisé par l'utilisateur (NULL = jamais choisi).
ALTER TABLE users ADD COLUMN last_space VARCHAR(12);

-- Configuration entreprise : taille + marqueurs d'essai.
-- (sector et country_code existent déjà via 014_admin_user_controls.sql)
ALTER TABLE enterprise_profiles ADD COLUMN company_size VARCHAR(20);
ALTER TABLE enterprise_profiles ADD COLUMN trial_started_at TIMESTAMPTZ;
ALTER TABLE enterprise_profiles ADD COLUMN trial_ends_at TIMESTAMPTZ;

-- État d'abonnement de l'espace entreprise (détaillé en phase 5).
ALTER TABLE enterprise_profiles ADD COLUMN subscription_status VARCHAR(20);

-- Collaborateurs d'une entreprise (rôles et permissions granulaires).
CREATE TABLE enterprise_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES enterprise_profiles(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role VARCHAR(20) NOT NULL
    CHECK (role IN ('owner', 'admin', 'accountant', 'manager', 'employee')),
  status VARCHAR(20) NOT NULL DEFAULT 'active'
    CHECK (status IN ('active', 'invited', 'suspended')),
  permissions JSONB NOT NULL DEFAULT '{}'::jsonb,
  invited_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (profile_id, user_id)
);

-- Propriétaires des entreprises déjà créées deviennent membres « owner ».
-- (table fraîchement créée donc vide : pas de doublon possible)
INSERT INTO enterprise_members (profile_id, user_id, role)
SELECT id, user_id, 'owner' FROM enterprise_profiles;

-- Essai de 14 jours unique pour les entreprises préexistantes (une seule fois).
UPDATE enterprise_profiles
SET trial_started_at = now(),
    trial_ends_at = now() + interval '14 days',
    subscription_status = 'trial'
WHERE trial_ends_at IS NULL;
