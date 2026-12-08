-- Migration 00021: Sabit TL (TRY) Fiyatlandırma, Yeni Cuma Paketi ve Sistem Test Paketi
-- Supabase SQL Editor üzerinden çalıştırabilirsiniz (Idempotent)

-- ==============================================================================
-- 1. PAKET TABLOSU ŞEMA GÜNCELLEMESİ
-- ==============================================================================

-- Görünürlük kolonu ekle (ileride test paketini gizlemek için de kullanılabilir)
ALTER TABLE public.packages
  ADD COLUMN IF NOT EXISTS is_admin_only boolean NOT NULL DEFAULT false;

-- Fiyat kolonlarının numeric(10, 2) olduğundan emin ol
ALTER TABLE public.packages
  ALTER COLUMN early_bird_price TYPE numeric(10, 2) USING early_bird_price::numeric,
  ALTER COLUMN round_1_price TYPE numeric(10, 2) USING round_1_price::numeric,
  ALTER COLUMN round_2_price TYPE numeric(10, 2) USING round_2_price::numeric;

-- Yeni paketlerin ('cuma', 'sistem-test' vb.) eklenebilmesi için eski katı id kısıtını esnet
ALTER TABLE public.packages DROP CONSTRAINT IF EXISTS packages_id_check;

ALTER TABLE public.packages DROP CONSTRAINT IF EXISTS packages_capacity_check;
ALTER TABLE public.packages ADD CONSTRAINT packages_capacity_check CHECK (capacity BETWEEN 1 AND 6);

-- ==============================================================================
-- 2. SABİT TL PAKETLERİ VE GÜNCEL FİYATLAR (2027 ASAMBLE)
-- ==============================================================================

-- Sıralama çakışmasını önlemek için mevcut sort_order değerlerini geçici olarak kaydır
UPDATE public.packages
SET sort_order = sort_order + 1000
WHERE sort_order < 1000;

-- 16 Adet Katılımcı Paketi (Tüm fiyatlar TRY / ₺ cinsindendir)
INSERT INTO public.packages (
  id, name, "group", capacity, nights, ceremony, gala, sort_order,
  early_bird_price, round_1_price, round_2_price, is_admin_only
) VALUES
  -- Konaklamalı: 1 Gece (Kişi Başı)
  ('1k-1g',      '1 Kişi · 1 Gece Konaklama',                                        'konaklamalı',  1, 1, true,  true,  1,  23500.00, 25000.00, 26500.00, false),
  ('2k-1g',      '2 Kişi · 1 Gece Konaklama',                                        'konaklamalı',  2, 1, true,  true,  2,  18500.00, 20000.00, 21000.00, false),
  ('3k-1g',      '3 Kişi · 1 Gece Konaklama',                                        'konaklamalı',  3, 1, true,  true,  3,  18000.00, 19500.00, 20500.00, false),

  -- Konaklamalı: 2 Gece (Kişi Başı)
  ('1k-2g',      '1 Kişi · 2 Gece Konaklama',                                        'konaklamalı',  1, 2, true,  true,  4,  35000.00, 37000.00, 38500.00, false),
  ('2k-2g',      '2 Kişi · 2 Gece Konaklama',                                        'konaklamalı',  2, 2, true,  true,  5,  25500.00, 27000.00, 28000.00, false),
  ('3k-2g',      '3 Kişi · 2 Gece Konaklama',                                        'konaklamalı',  3, 2, true,  true,  6,  24000.00, 26000.00, 27000.00, false),

  -- Konaklamalı: 3 Gece (Kişi Başı)
  ('1k-3g',      '1 Kişi · 3 Gece Konaklama',                                        'konaklamalı',  1, 3, true,  true,  7,  47000.00, 48500.00, 50000.00, false),
  ('2k-3g',      '2 Kişi · 3 Gece Konaklama',                                        'konaklamalı',  2, 3, true,  true,  8,  33500.00, 35000.00, 36000.00, false),
  ('3k-3g',      '3 Kişi · 3 Gece Konaklama',                                        'konaklamalı',  3, 3, true,  true,  9,  31500.00, 33000.00, 34000.00, false),

  -- Aile Odası Paketleri (2 Yetişkin + Zorunlu 1 Çocuk + Opsiyonel 1 Çocuk)
  ('aile-1g',    'Aile Odası · 1 Gece Konaklama',                                    'konaklamalı',  4, 1, true,  true,  10, 19500.00, 21500.00, 22500.00, false),
  ('aile-2g',    'Aile Odası · 2 Gece Konaklama',                                    'konaklamalı',  4, 2, true,  true,  11, 26500.00, 28500.00, 29500.00, false),
  ('aile-3g',    'Aile Odası · 3 Gece Konaklama',                                    'konaklamalı',  4, 3, true,  true,  12, 35000.00, 36500.00, 37500.00, false),

  -- Konaklamasız Paketler
  ('toren',      'Günübirlik (Sadece Asamble) — Cumartesi Günü Katılımı İçindir',    'konaklamasız', 1, 0, true,  false, 13, 4000.00,  4000.00,  4000.00,  false),
  ('cuma',       'Günübirlik (Sadece Cuma Günü)',                                    'konaklamasız', 1, 0, true,  false, 14, 4000.00,  4000.00,  4000.00,  false),
  ('gala',       'Gala',                                                             'konaklamasız', 1, 0, false, true,  15, 6000.00,  6000.00,  6000.00,  false),
  ('gala-toren', 'Günübirlik + Gala',                                                'konaklamasız', 1, 0, true,  true,  16, 10000.00, 10000.00, 10000.00, false)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  "group" = EXCLUDED."group",
  capacity = EXCLUDED.capacity,
  nights = EXCLUDED.nights,
  ceremony = EXCLUDED.ceremony,
  gala = EXCLUDED.gala,
  sort_order = EXCLUDED.sort_order,
  early_bird_price = EXCLUDED.early_bird_price,
  round_1_price = EXCLUDED.round_1_price,
  round_2_price = EXCLUDED.round_2_price,
  is_admin_only = EXCLUDED.is_admin_only;

-- ==============================================================================
-- 3. SİSTEM TEST PAKETİ (1 ₺ - KOMİTE TESTİ İÇİN TÜM KULLANICILARA AÇIK)
-- ==============================================================================

-- Halihazırda oluşturulmuş bir Sistem Test Paketi varsa 1 TL ve herkese açık yap
UPDATE public.packages
SET
  name = 'Sistem Test Paketi',
  early_bird_price = 1.00,
  round_1_price = 1.00,
  round_2_price = 1.00,
  is_admin_only = false
WHERE id IN ('sistem-test', 'test', 'test-paketi', 'sistem_test')
   OR name ILIKE '%sistem test%';

-- Yoksa yeni 'sistem-test' paketini oluştur
INSERT INTO public.packages (
  id, name, "group", capacity, nights, ceremony, gala, sort_order,
  early_bird_price, round_1_price, round_2_price, is_admin_only
)
SELECT
  'sistem-test', 'Sistem Test Paketi', 'konaklamasız', 1, 0, true, true, 99,
  1.00, 1.00, 1.00, false
WHERE NOT EXISTS (
  SELECT 1 FROM public.packages
  WHERE id = 'sistem-test' OR name ILIKE '%sistem test%'
);

-- ==============================================================================
-- 4. RLS POLİTİKASI: PAKET OKUMA İZNİ
-- ==============================================================================
ALTER TABLE public.packages ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can read packages" ON public.packages;
DROP POLICY IF EXISTS "Anyone can read public packages, admins read all" ON public.packages;

CREATE POLICY "Anyone can read public packages, admins read all"
  ON public.packages FOR SELECT
  USING (
    is_admin_only = false
    OR EXISTS (
      SELECT 1 FROM public.profiles p
      WHERE p.id = auth.uid() AND p.role = 'admin'
    )
  );

-- ==============================================================================
-- 5. ÖDEME İŞLEMLERİ VARSAYILAN PARA BİRİMİNİ TRY YAP
-- ==============================================================================
ALTER TABLE public.payment_transactions
  ALTER COLUMN currency SET DEFAULT 'TRY';

ALTER TABLE public.payment_transactions
  ALTER COLUMN original_currency SET DEFAULT 'TRY';