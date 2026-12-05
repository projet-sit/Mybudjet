-- 020 : paiements d'abonnement (SasPay) et journal des webhooks.
-- Ajoutatif uniquement : aucune table existante n'est modifiée ni supprimée.
-- Les montants restent des entiers BIGINT en XOF (jamais de flottants).

-- Un paiement d'abonnement représente une tentative de règlement d'un plan.
-- `provider_reference` est l'identifiant de session de checkout SasPay : il est
-- unique car une session ne doit jamais activer deux abonnements.
CREATE TABLE IF NOT EXISTS subscription_payments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  profile_id UUID NOT NULL REFERENCES enterprise_profiles(id) ON DELETE CASCADE,
  plan_id UUID NOT NULL REFERENCES subscription_plans(id),
  provider VARCHAR(20) NOT NULL DEFAULT 'saspay',
  provider_reference VARCHAR(180) NOT NULL,
  transaction_reference VARCHAR(180),
  provider_status VARCHAR(40),
  amount_xof BIGINT NOT NULL CHECK (amount_xof >= 0),
  currency VARCHAR(3) NOT NULL DEFAULT 'XOF',
  status VARCHAR(20) NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'paid', 'failed', 'cancelled', 'expired')),
  checkout_url TEXT,
  description VARCHAR(255) NOT NULL DEFAULT '',
  customer_email VARCHAR(254),
  customer_name VARCHAR(180),
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
  raw_payload JSONB,
  paid_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_subscription_payments_provider_ref
  ON subscription_payments (provider, provider_reference);
CREATE INDEX IF NOT EXISTS idx_subscription_payments_user
  ON subscription_payments (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_subscription_payments_profile
  ON subscription_payments (profile_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_subscription_payments_status
  ON subscription_payments (status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_subscription_payments_transaction
  ON subscription_payments (transaction_reference);

-- Idempotence des webhooks : une même livraison ne doit jamais être rejouée.
-- La clé est dérivée de l'event et de l'identifiant fournisseur (pas de
-- l'horodatage, qui change à chaque nouvelle tentative de livraison).
CREATE TABLE IF NOT EXISTS payment_events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  provider VARCHAR(20) NOT NULL DEFAULT 'saspay',
  event_key VARCHAR(255) NOT NULL,
  event_type VARCHAR(80) NOT NULL,
  provider_reference VARCHAR(180),
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  outcome VARCHAR(40) NOT NULL DEFAULT 'processed',
  processed_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_payment_events_key
  ON payment_events (provider, event_key);
CREATE INDEX IF NOT EXISTS idx_payment_events_type
  ON payment_events (event_type, processed_at DESC);
