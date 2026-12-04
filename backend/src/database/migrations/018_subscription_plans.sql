-- 018 : plans d'abonnement et essai gratuit prolongé
-- Tables et marquage pour la gestion des plans (SESACO, abonnements).
-- Ajoutatif uniquement : aucune table existante n'est modifiée ni supprimée.

-- État d'essai / abonnement enrichi sur enterprise_profiles.
-- Si trial_ends_at est passé, l'utilisateur repasse en état 'none'.
-- On ajoute subscription_started_at pour suivre le début d'abonnement payant.
ALTER TABLE enterprise_profiles ADD COLUMN subscription_started_at TIMESTAMPTZ;
ALTER TABLE enterprise_profiles ADD COLUMN subscription_ends_at TIMESTAMPTZ;

-- Table des plans d'abonnement (SESACO / public / premium).
CREATE TABLE IF NOT EXISTS subscription_plans (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(80) NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  price_xof BIGINT NOT NULL DEFAULT 0 CHECK (price_xof >= 0),
  billing_period VARCHAR(20) NOT NULL CHECK (billing_period IN ('monthly','yearly')),
  features JSONB NOT NULL DEFAULT '[]'::jsonb,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Index par période et actif pour les requêtes fréquentes.
CREATE INDEX IF NOT EXISTS idx_subscription_plans_active
  ON subscription_plans (is_active, billing_period);

-- Table des abonnements actifs d'un profil (1 profil = 1 abonnement actif).
CREATE TABLE IF NOT EXISTS enterprise_subscriptions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES enterprise_profiles(id) ON DELETE CASCADE,
  plan_id UUID NOT NULL REFERENCES subscription_plans(id),
  status VARCHAR(20) NOT NULL DEFAULT 'active' CHECK (status IN ('trial','active','canceled','expired')),
  started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  ends_at TIMESTAMPTZ NOT NULL DEFAULT now() + interval '30 days',
  cancelled_at TIMESTAMPTZ,
  payment_reference VARCHAR(180), -- référence du paiement (Stripe, etc.)
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Index pour retrouver l'abonnement d'un profil et par date.
CREATE INDEX IF NOT EXISTS idx_enterprise_subscriptions_profile
  ON enterprise_subscriptions (profile_id);
CREATE INDEX IF NOT EXISTS idx_enterprise_subscriptions_ends
  ON enterprise_subscriptions (ends_at);

-- Migration de sécurité : convertir les profils en état 'trial' si trial_started_at
-- existe mais que trial_ends_at est déjà passé (essai expiré non géré).
-- Cette logique sera appliquée côté service via une migration de données incrémentale.
