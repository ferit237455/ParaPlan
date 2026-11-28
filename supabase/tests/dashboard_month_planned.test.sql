-- =============================================================================
-- pgTAP Test Paketi: Dashboard "Bu Ay Planlanan Ödemeler" ve
-- private.compute_month_planned_due_date (Migration 12)
-- Çalıştırma: npx supabase test db
-- =============================================================================

BEGIN;

SELECT plan(26);

-- -----------------------------------------------------------------------------
-- 1. Fonksiyon EXECUTE İzinleri
-- -----------------------------------------------------------------------------
SELECT is(
  has_function_privilege('authenticated', 'private.compute_month_planned_due_date(date, text, date)', 'EXECUTE'),
  false,
  'authenticated cannot execute private.compute_month_planned_due_date'
);

SELECT is(
  has_function_privilege('anon', 'private.compute_month_planned_due_date(date, text, date)', 'EXECUTE'),
  false,
  'anon cannot execute private.compute_month_planned_due_date'
);

SELECT is(
  has_function_privilege('authenticated', 'public.get_workspace_dashboard(uuid)', 'EXECUTE'),
  true,
  'authenticated can execute public.get_workspace_dashboard'
);

SELECT is(
  has_function_privilege('anon', 'public.get_workspace_dashboard(uuid)', 'EXECUTE'),
  false,
  'anon cannot execute public.get_workspace_dashboard'
);

-- -----------------------------------------------------------------------------
-- 2. private.compute_month_planned_due_date Birim Testleri
-- -----------------------------------------------------------------------------

-- Aylık: aynı ayın geçmiş günü dahil (referans 28 Kasım, vade 5 Kasım)
SELECT is(
  private.compute_month_planned_due_date(DATE '2026-11-05', 'monthly', DATE '2026-11-28'),
  DATE '2026-11-05',
  'monthly: past day in current calendar month is included'
);

-- Aylık: aynı ayın son günü dahil (referans 15 Kasım, vade 30 Kasım)
SELECT is(
  private.compute_month_planned_due_date(DATE '2026-11-30', 'monthly', DATE '2026-11-15'),
  DATE '2026-11-30',
  'monthly: future day in current calendar month is included'
);

-- Senaryo A: next_due_date gelecek ayda (5 Aralık) -> Kasım'da NULL (geriye projeksiyon yok)
SELECT is(
  private.compute_month_planned_due_date(DATE '2026-12-05', 'monthly', DATE '2026-11-28'),
  NULL::date,
  'scenario A: future anchor (Dec 5) is excluded from Nov 2026 (no backward projection)'
);

-- Senaryo B: 31 Ocak çapa -> Şubat (28 Şubat), Mart (31 Mart), Nisan (30 Nisan), Aralık 2025 (NULL)
SELECT is(
  private.compute_month_planned_due_date(DATE '2026-01-31', 'monthly', DATE '2026-02-10'),
  DATE '2026-02-28',
  'scenario B: Jan 31 anchor -> Feb 2026 clamps to Feb 28'
);

SELECT is(
  private.compute_month_planned_due_date(DATE '2026-01-31', 'monthly', DATE '2026-03-10'),
  DATE '2026-03-31',
  'scenario B: Jan 31 anchor -> Mar 2026 preserves Mar 31'
);

SELECT is(
  private.compute_month_planned_due_date(DATE '2026-01-31', 'monthly', DATE '2026-04-10'),
  DATE '2026-04-30',
  'scenario B: Jan 31 anchor -> Apr 2026 clamps to Apr 30'
);

SELECT is(
  private.compute_month_planned_due_date(DATE '2026-01-31', 'monthly', DATE '2025-12-15'),
  NULL::date,
  'Jan 31 2026 anchor -> Dec 2025 is NULL'
);

-- Artık yıl: 29 Şubat 2024 yıllık -> Şubat 2025 (28 Şubat), Mart 2025 (NULL), Şubat 2028 (29 Şubat)
SELECT is(
  private.compute_month_planned_due_date(DATE '2024-02-29', 'annual', DATE '2025-02-01'),
  DATE '2025-02-28',
  'leap year annual: Feb 29 2024 -> Feb 2025 clamps to Feb 28'
);

SELECT is(
  private.compute_month_planned_due_date(DATE '2024-02-29', 'annual', DATE '2025-03-01'),
  NULL::date,
  'leap year annual: Feb 29 2024 -> Mar 2025 is NULL'
);

SELECT is(
  private.compute_month_planned_due_date(DATE '2024-02-29', 'annual', DATE '2028-02-15'),
  DATE '2028-02-29',
  'leap year annual: Feb 29 2024 -> Feb 2028 preserves Feb 29'
);

-- 3 aylık: yıl geçişi ve denk gelmeyen aylar
SELECT is(
  private.compute_month_planned_due_date(DATE '2026-11-15', 'quarterly', DATE '2026-12-10'),
  NULL::date,
  'quarterly: non-matching month (Dec) returns NULL'
);

SELECT is(
  private.compute_month_planned_due_date(DATE '2026-11-15', 'quarterly', DATE '2027-02-01'),
  DATE '2027-02-15',
  'quarterly: year rollover (Nov 2026 -> Feb 2027) matches Feb 15'
);

-- 6 aylık: denk gelen ve gelmeyen ay
SELECT is(
  private.compute_month_planned_due_date(DATE '2026-05-20', 'semi_annual', DATE '2026-11-01'),
  DATE '2026-11-20',
  'semi_annual: May 20 -> Nov 2026 matches Nov 20'
);

SELECT is(
  private.compute_month_planned_due_date(DATE '2026-05-20', 'semi_annual', DATE '2026-10-01'),
  NULL::date,
  'semi_annual: May 20 -> Oct 2026 returns NULL'
);

-- -----------------------------------------------------------------------------
-- 3. get_workspace_dashboard Entegrasyon, İzolasyon ve Regresyon Testleri
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_u1          uuid := '7e000000-0000-0000-0000-000000000001';
  v_u2          uuid := '7e000000-0000-0000-0000-000000000002';
  v_personal_ws uuid;
  v_hh_ws       uuid := '7e100000-0000-0000-0000-000000000001';
  v_today       date := private.today_tr();
  v_month_start date := date_trunc('month', v_today)::date;
  v_next_month  date := (v_month_start + INTERVAL '1 month')::date;
  v_prev_month  date := (v_month_start - INTERVAL '1 month')::date;
BEGIN
  INSERT INTO auth.users (
    id, instance_id, aud, role, email, encrypted_password,
    email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at
  ) VALUES
    (v_u1, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
     'phase_dash1@test.local', '', now(), '{"provider":"email","providers":["email"]}'::jsonb,
     '{"full_name":"Dash User 1"}'::jsonb, now(), now()),
    (v_u2, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
     'phase_dash2@test.local', '', now(), '{"provider":"email","providers":["email"]}'::jsonb,
     '{"full_name":"Dash User 2"}'::jsonb, now(), now());

  SELECT id INTO v_personal_ws
    FROM public.workspaces
   WHERE owner_id = v_u1 AND type = 'personal';

  INSERT INTO public.workspaces (id, name, type, owner_id)
  VALUES (v_hh_ws, 'Test Hane', 'household', v_u1);

  INSERT INTO public.workspace_members (workspace_id, user_id, role)
  VALUES (v_hh_ws, v_u1, 'owner');

  -- Kişisel workspace ödemeleri:
  -- 1) Aylık, bu ayın 1'inde (geçmiş/bugün) -> DAHİL: 100.00 (monthly_eq: 100.00)
  -- 2) 3 Aylık, 3 ay önceden çapa -> bu ayda vadesi var -> DAHİL: 300.00 (monthly_eq: 100.00)
  -- 3) 3 Aylık, 1 ay önceden çapa -> bu ayda vadesi YOK -> HARİÇ: 0 (monthly_eq: 200.00)
  -- 4) Yıllık, gelecek ay çapa -> bu ayda vadesi YOK -> HARİÇ: 0 (monthly_eq: 100.00)
  -- 5) Aylık 0 TL ücretsiz deneme, bu ayın 1'inde -> count DAHİL, tutar +0.00 (monthly_eq: 0.00)
  -- 6) Aylık, end_date geçmiş ama is_active = true -> Migration 9 gereği DAHİL: 50.00 (monthly_eq: 50.00)
  -- 7) Pasif ödeme (is_active = false), bu ayın 1'inde -> HARİÇ
  --
  -- Beklenen Kişisel:
  --   active_count                = 6
  --   current_month_planned_total = 100 + 300 + 0 + 50 = 450.00
  --   current_month_planned_count = 4 (ödeme #1, #2, #5, #6)
  --   monthly_total               = 100 + 100 + 200 + 100 + 0 + 50 = 550.00
  --   yearly_total                = 550.00 * 12 = 6600.00
  INSERT INTO public.recurring_payments
    (workspace_id, created_by, name, category, amount, frequency, start_date, next_due_date, end_date, is_active)
  VALUES
    (v_personal_ws, v_u1, 'Aylık Temel',     'subscription',  100.00, 'monthly',   v_month_start, v_month_start, NULL, true),
    (v_personal_ws, v_u1, '3 Aylık Bu Ay',   'utilities',     300.00, 'quarterly', (v_month_start - INTERVAL '3 months')::date, (v_month_start - INTERVAL '3 months')::date, NULL, true),
    (v_personal_ws, v_u1, '3 Aylık Diğer',   'insurance',     600.00, 'quarterly', v_prev_month,  v_prev_month,  NULL, true),
    (v_personal_ws, v_u1, 'Yıllık Gelecek',  'other',        1200.00, 'annual',    v_next_month,  v_next_month,  NULL, true),
    (v_personal_ws, v_u1, 'Ücretsiz Deneme', 'streaming',       0.00, 'monthly',   v_month_start, v_month_start, NULL, true),
    (v_personal_ws, v_u1, 'Bitişi Geçmiş',   'streaming',      50.00, 'monthly',   v_prev_month,  v_prev_month,  v_prev_month, true),
    (v_personal_ws, v_u1, 'Pasif Ödeme',     'rent',          999.00, 'monthly',   v_month_start, v_month_start, NULL, false);

  -- Hane workspace ödemesi (kişisel ile karışmamalı): 750.00 aylık bu ay
  INSERT INTO public.recurring_payments
    (workspace_id, created_by, name, category, amount, frequency, start_date, next_due_date, end_date, is_active)
  VALUES
    (v_hh_ws, v_u1, 'Hane Kira', 'rent', 750.00, 'monthly', v_month_start, v_month_start, NULL, true);
END $$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '7e000000-0000-0000-0000-000000000001', true);
SELECT set_config('request.jwt.claims', '{"sub":"7e000000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- Kişisel workspace kontrolleri
SELECT is(
  (SELECT (public.get_workspace_dashboard(id)->>'current_month_planned_total')
     FROM public.workspaces WHERE owner_id = '7e000000-0000-0000-0000-000000000001' AND type = 'personal'),
  '450.00',
  'personal dashboard current_month_planned_total equals 450.00'
);

SELECT is(
  (SELECT (public.get_workspace_dashboard(id)->>'current_month_planned_count')::int
     FROM public.workspaces WHERE owner_id = '7e000000-0000-0000-0000-000000000001' AND type = 'personal'),
  4,
  'personal dashboard current_month_planned_count equals 4 (including 0 TL trial, excluding passive & non-matching)'
);

SELECT is(
  (SELECT (public.get_workspace_dashboard(id)->>'active_count')::int
     FROM public.workspaces WHERE owner_id = '7e000000-0000-0000-0000-000000000001' AND type = 'personal'),
  6,
  'personal dashboard active_count preserved (6)'
);

SELECT is(
  (SELECT (public.get_workspace_dashboard(id)->>'monthly_total')
     FROM public.workspaces WHERE owner_id = '7e000000-0000-0000-0000-000000000001' AND type = 'personal'),
  '550.00',
  'personal dashboard monthly_total regression preserved (550.00)'
);

SELECT is(
  (SELECT (public.get_workspace_dashboard(id)->>'yearly_total')
     FROM public.workspaces WHERE owner_id = '7e000000-0000-0000-0000-000000000001' AND type = 'personal'),
  '6600.00',
  'personal dashboard yearly_total regression preserved (6600.00)'
);

-- Hane workspace izolasyon kontrolü
SELECT is(
  (public.get_workspace_dashboard('7e100000-0000-0000-0000-000000000001')->>'current_month_planned_total'),
  '750.00',
  'household dashboard current_month_planned_total is isolated (750.00)'
);

SELECT is(
  (public.get_workspace_dashboard('7e100000-0000-0000-0000-000000000001')->>'current_month_planned_count')::int,
  1,
  'household dashboard current_month_planned_count is isolated (1)'
);

-- Üye olmayan kullanıcı erişimi reddedilir (42501)
SELECT set_config('request.jwt.claim.sub', '7e000000-0000-0000-0000-000000000002', true);
SELECT set_config('request.jwt.claims', '{"sub":"7e000000-0000-0000-0000-000000000002","role":"authenticated"}', true);

SELECT throws_ok(
  $$ SELECT public.get_workspace_dashboard('7e100000-0000-0000-0000-000000000001') $$,
  '42501',
  NULL,
  'non-member cannot call get_workspace_dashboard on household'
);

RESET ROLE;

SELECT * FROM finish();

ROLLBACK;
