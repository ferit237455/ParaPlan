-- =============================================================================
-- Faz 7D (D4) pgTAP Test Paketi: Eski Kayıtların Periyodik Temizliği
-- Çalıştırma: npx supabase test db
-- =============================================================================

BEGIN;

SELECT plan(8);

-- Test kullanıcısı ve kişisel workspace + örnek ödeme oluştur
DO $$
DECLARE
  v_uid uuid := '7d000000-0000-0000-0000-000000000001';
  v_ws  uuid;
  v_pay uuid;
BEGIN
  INSERT INTO auth.users (
    id, instance_id, aud, role, email, encrypted_password,
    email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at
  ) VALUES (
    v_uid,
    '00000000-0000-0000-0000-000000000000',
    'authenticated',
    'authenticated',
    'phase7d_cleanup@test.local',
    '',
    now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    '{"full_name":"Phase 7D Cleanup"}'::jsonb,
    now(),
    now()
  );

  SELECT id INTO v_ws
    FROM public.workspaces
   WHERE owner_id = v_uid AND type = 'personal';

  INSERT INTO public.recurring_payments (
    workspace_id, created_by, name, category, amount, frequency,
    start_date, next_due_date, is_active
  ) VALUES (
    v_ws, v_uid, 'Test Abonelik', 'streaming', 99.90, 'monthly',
    DATE '2026-01-01', DATE '2026-12-01', true
  )
  RETURNING id INTO v_pay;

  -- join_code_attempts: 31 gün eski (silinmeli) ve 29 gün eski (kalmalı)
  INSERT INTO public.join_code_attempts (user_id, success, attempted_at) VALUES
    (v_uid, false, TIMESTAMPTZ '2026-11-27 06:00:00+00' - INTERVAL '31 days'),
    (v_uid, false, TIMESTAMPTZ '2026-11-27 06:00:00+00' - INTERVAL '29 days');

  -- notifications:
  -- 1) Okunmuş, read_at 91 gün eski -> SİLİNMELİ
  -- 2) Okunmuş, read_at 89 gün eski -> KALMALI
  -- 3) Okunmamış, created_at 120 gün eski -> KALMALI (okunmamışa dokunulmaz)
  -- 4) Eski oluşturulmuş (120 gün) ama yeni okunmuş (10 gün önce) -> KALMALI
  INSERT INTO public.notifications (user_id, workspace_id, payment_id, kind, due_date, read_at, created_at) VALUES
    (v_uid, v_ws, v_pay, 'payment_due', DATE '2026-08-01',
     TIMESTAMPTZ '2026-11-27 06:00:00+00' - INTERVAL '91 days',
     TIMESTAMPTZ '2026-11-27 06:00:00+00' - INTERVAL '95 days'),
    (v_uid, v_ws, v_pay, 'payment_due', DATE '2026-08-15',
     TIMESTAMPTZ '2026-11-27 06:00:00+00' - INTERVAL '89 days',
     TIMESTAMPTZ '2026-11-27 06:00:00+00' - INTERVAL '95 days'),
    (v_uid, v_ws, v_pay, 'payment_due', DATE '2026-07-01',
     NULL,
     TIMESTAMPTZ '2026-11-27 06:00:00+00' - INTERVAL '120 days'),
    (v_uid, v_ws, v_pay, 'payment_due', DATE '2026-07-15',
     TIMESTAMPTZ '2026-11-27 06:00:00+00' - INTERVAL '10 days',
     TIMESTAMPTZ '2026-11-27 06:00:00+00' - INTERVAL '120 days');
END $$;

-- 1. authenticated ve anon rolleri private.cleanup_old_records çağırabilmemeli
SELECT is(
  has_function_privilege('authenticated', 'private.cleanup_old_records(timestamptz)', 'EXECUTE'),
  false,
  'authenticated cannot execute private.cleanup_old_records'
);

SELECT is(
  has_function_privilege('anon', 'private.cleanup_old_records(timestamptz)', 'EXECUTE'),
  false,
  'anon cannot execute private.cleanup_old_records'
);

-- Temizliği referans zamanla çalıştır
SELECT private.cleanup_old_records(TIMESTAMPTZ '2026-11-27 06:00:00+00');

-- 2. 31 gün eski join_code_attempts silinmiş olmalı, 29 gün eski kalmalı
SELECT is(
  (SELECT count(*)::int FROM public.join_code_attempts
    WHERE user_id = '7d000000-0000-0000-0000-000000000001'),
  1,
  'only recent join_code_attempts (< 30 days) remain after cleanup'
);

-- 3. 91 gün önce okunmuş bildirim silinmiş olmalı
SELECT is(
  (SELECT count(*)::int FROM public.notifications
    WHERE user_id = '7d000000-0000-0000-0000-000000000001'
      AND due_date = DATE '2026-08-01'),
  0,
  'read notification older than 90 days (by read_at) is deleted'
);

-- 4. 89 gün önce okunmuş bildirim korunmalı
SELECT is(
  (SELECT count(*)::int FROM public.notifications
    WHERE user_id = '7d000000-0000-0000-0000-000000000001'
      AND due_date = DATE '2026-08-15'),
  1,
  'read notification younger than 90 days (by read_at) is preserved'
);

-- 5. 120 gün eski okunmamış bildirim korunmalı
SELECT is(
  (SELECT count(*)::int FROM public.notifications
    WHERE user_id = '7d000000-0000-0000-0000-000000000001'
      AND due_date = DATE '2026-07-01'),
  1,
  'unread notification older than 90 days is preserved'
);

-- 6. 120 gün önce oluşturulmuş ama 10 gün önce okunmuş bildirim korunmalı
SELECT is(
  (SELECT count(*)::int FROM public.notifications
    WHERE user_id = '7d000000-0000-0000-0000-000000000001'
      AND due_date = DATE '2026-07-15'),
  1,
  'old notification read recently (10 days ago) is preserved'
);

-- 7. İkinci kez çalıştırıldığında idempotent olmalı (kalan 3 bildirim değişmez)
SELECT private.cleanup_old_records(TIMESTAMPTZ '2026-11-27 06:00:00+00');

SELECT is(
  (SELECT count(*)::int FROM public.notifications
    WHERE user_id = '7d000000-0000-0000-0000-000000000001'),
  3,
  'cleanup_old_records is idempotent on repeated execution'
);

SELECT * FROM finish();

ROLLBACK;
