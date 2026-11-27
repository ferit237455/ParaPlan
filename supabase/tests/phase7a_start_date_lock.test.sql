-- =============================================================================
-- Faz 7A (M1) — recurring_payments.start_date Değişmezlik pgTAP Testleri
-- =============================================================================
BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SELECT plan(9);

-- 1. Kolon bazlı UPDATE izin kontrolleri
SELECT ok(
  NOT has_column_privilege('authenticated', 'public.recurring_payments', 'start_date', 'UPDATE'),
  'authenticated rolünün recurring_payments.start_date üzerinde UPDATE izni yok'
);
SELECT ok(
  NOT has_column_privilege('anon', 'public.recurring_payments', 'start_date', 'UPDATE'),
  'anon rolünün recurring_payments.start_date üzerinde UPDATE izni yok'
);
SELECT ok(
  has_column_privilege('authenticated', 'public.recurring_payments', 'start_date', 'INSERT'),
  'authenticated rolünün recurring_payments.start_date üzerinde INSERT izni korunur'
);
SELECT ok(
  has_column_privilege('authenticated', 'public.recurring_payments', 'amount', 'UPDATE')
  AND has_column_privilege('authenticated', 'public.recurring_payments', 'name', 'UPDATE')
  AND has_column_privilege('authenticated', 'public.recurring_payments', 'next_due_date', 'UPDATE')
  AND has_column_privilege('authenticated', 'public.recurring_payments', 'end_date', 'UPDATE')
  AND has_column_privilege('authenticated', 'public.recurring_payments', 'assigned_to', 'UPDATE')
  AND has_column_privilege('authenticated', 'public.recurring_payments', 'is_active', 'UPDATE'),
  'Diğer izinli ödeme kolonlarında authenticated UPDATE yetkisi korunur'
);

-- 2. Fixture: Test kullanıcısı
DO $$
BEGIN
  INSERT INTO auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  VALUES (
    '7a111111-1111-1111-1111-111111111111',
    '00000000-0000-0000-0000-000000000000',
    'authenticated',
    'authenticated',
    'phase7a@test.local',
    '{"full_name":"Faz7A Test"}',
    now(),
    now()
  );
END $$;

CREATE TEMP TABLE _t7a (payment_id uuid);
GRANT ALL ON TABLE _t7a TO authenticated;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '7a111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"7a111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

-- 3. Normal ödeme oluşturma çalışır
SELECT lives_ok(
  $$
    WITH ins AS (
      INSERT INTO public.recurring_payments
        (workspace_id, name, category, amount, frequency, start_date, next_due_date)
      SELECT id, 'Test İnternet', 'utilities', 350.00, 'monthly', '2026-11-01'::date, '2026-12-01'::date
        FROM public.workspaces
       WHERE owner_id = '7a111111-1111-1111-1111-111111111111'
         AND type = 'personal'
      RETURNING id
    )
    INSERT INTO _t7a SELECT id FROM ins;
  $$,
  'Normal ödeme oluşturma (start_date dahil) çalışır'
);

-- 4. İzinli alanlar (tutar, ad, sonraki tarih, aktiflik) düzenlenebilir
SELECT lives_ok(
  $$
    UPDATE public.recurring_payments
       SET name = 'Test Fiber İnternet',
           amount = 420.50,
           next_due_date = '2026-12-15'::date,
           notes = 'Güncellendi'
     WHERE id = (SELECT payment_id FROM _t7a LIMIT 1);
  $$,
  'Ödeme tutarı ve diğer izinli alanlar düzenlenebilir'
);

SELECT is(
  (SELECT amount FROM public.recurring_payments WHERE id = (SELECT payment_id FROM _t7a LIMIT 1)),
  420.50::numeric(12, 2),
  'Güncellenen tutar doğru kaydedildi'
);

-- 5. authenticated rolü start_date güncellemeye çalışırsa reddedilir (42501 permission denied)
SELECT throws_ok(
  $$
    UPDATE public.recurring_payments
       SET start_date = '2026-01-01'::date
     WHERE id = (SELECT payment_id FROM _t7a LIMIT 1);
  $$,
  '42501',
  NULL,
  'authenticated rolü start_date alanını doğrudan güncelleyemez'
);

-- 6. Trigger koruması: postgres rolüyle dahi start_date değişikliği engellenir (42501)
RESET ROLE;
SELECT throws_ok(
  $$
    UPDATE public.recurring_payments
       SET start_date = '2026-01-01'::date
     WHERE id = (SELECT payment_id FROM _t7a LIMIT 1);
  $$,
  '42501',
  NULL,
  'lock_payment_workspace trigger''ı start_date değişimini DB seviyesinde engeller'
);

SELECT * FROM finish();
ROLLBACK;
