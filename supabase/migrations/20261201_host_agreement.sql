-- Host agreement + paid-stay zoning confirmation (Pierson's decision 2026-12-01).
--
-- RVnB now leads with free one-night stays at local businesses. Every host
-- agrees that they alone are responsible for laws, zoning, permits, HOA rules,
-- taxes and insurance at their property (terms.html#host). A host who charges
-- must also confirm their city and county codes allow paid overnight RV parking
-- at that location.
--
-- Columns only. Enforcement is in 20261201b_require_paid_zoning.sql, applied
-- after the RVnB app update that sends these fields is out (the app version in
-- App Review doesn't send them).

alter table public.partners
  add column if not exists host_terms_accepted_at timestamptz,
  add column if not exists paid_zoning_confirmed_at timestamptz;
