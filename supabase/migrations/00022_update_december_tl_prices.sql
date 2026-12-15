-- Update the issued TRY package prices and registration windows.
-- Safe to re-run: package rows and pricing period rows are updated by primary key.

BEGIN;

UPDATE public.packages AS p
SET
  early_bird_price = v.early_bird_price,
  round_1_price = v.round_1_price,
  round_2_price = v.round_2_price
FROM (VALUES
  ('1k-1g',      22000.00::numeric, 24500.00::numeric, 26000.00::numeric),
  ('2k-1g',      16250.00::numeric, 18000.00::numeric, 19000.00::numeric),
  ('3k-1g',      14000.00::numeric, 15500.00::numeric, 16500.00::numeric),
  ('1k-2g',      35000.00::numeric, 37500.00::numeric, 39000.00::numeric),
  ('2k-2g',      23500.00::numeric, 26000.00::numeric, 27500.00::numeric),
  ('3k-2g',      22000.00::numeric, 24500.00::numeric, 26000.00::numeric),
  ('1k-3g',      47000.00::numeric, 48500.00::numeric, 50000.00::numeric),
  ('2k-3g',      31500.00::numeric, 34000.00::numeric, 35500.00::numeric),
  ('3k-3g',      30000.00::numeric, 32500.00::numeric, 34000.00::numeric),
  ('aile-1g',    19500.00::numeric, 21500.00::numeric, 22500.00::numeric),
  ('aile-2g',    26500.00::numeric, 28500.00::numeric, 29500.00::numeric),
  ('aile-3g',    35000.00::numeric, 36500.00::numeric, 37500.00::numeric),
  ('toren',       4000.00::numeric,  4000.00::numeric,  4000.00::numeric),
  ('cuma',        4000.00::numeric,  4000.00::numeric,  4000.00::numeric),
  ('gala',        6000.00::numeric,  6000.00::numeric,  6000.00::numeric),
  ('gala-toren', 10000.00::numeric, 10000.00::numeric, 10000.00::numeric),
  ('sistem-test',    1.00::numeric,     1.00::numeric,     1.00::numeric)
) AS v(id, early_bird_price, round_1_price, round_2_price)
WHERE p.id = v.id;

INSERT INTO public.pricing_periods (id, label, starts_at, ends_at)
VALUES
  ('early_bird', 'Erken Kayıt', '2026-12-10 00:00:00+03', '2026-12-31 23:59:59+03'),
  ('round_1', '1. Dönem', '2027-01-01 00:00:00+03', '2027-02-15 23:59:59+03'),
  ('round_2', '2. Dönem', '2027-02-16 00:00:00+03', '9999-12-31 23:59:59+03')
ON CONFLICT (id) DO UPDATE SET
  label = EXCLUDED.label,
  starts_at = EXCLUDED.starts_at,
  ends_at = EXCLUDED.ends_at;

COMMIT;
