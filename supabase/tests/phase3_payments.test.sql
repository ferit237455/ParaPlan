-- =============================================================================
-- Faz 3 Ödemeler, Dashboard, Otomatik Vade ve Bitiş Bildirimleri pgTAP Testleri
-- =============================================================================
BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SELECT plan(45);

-- -----------------------------------------------------------------------------
-- 1. Fonksiyon EXECUTE İzinleri
-- -----------------------------------------------------------------------------
SELECT ok(NOT has_function_privilege('authenticated', 'private.today_tr()', 'EXECUTE'),
          'authenticated -> private.today_tr EXECUTE yok');
SELECT ok(NOT has_function_privilege('authenticated', 'private.compute_next_due_date(date, text, date, date)', 'EXECUTE'),
          'authenticated -> private.compute_next_due_date EXECUTE yok');
SELECT ok(NOT has_function_privilege('authenticated', 'private.generate_ending_notifications(uuid, date)', 'EXECUTE'),
          'authenticated -> private.generate_ending_notifications EXECUTE yok');

SELECT ok(has_function_privilege('authenticated', 'public.get_workspace_dashboard(uuid)', 'EXECUTE'),
          'authenticated -> get_workspace_dashboard EXECUTE var');
SELECT ok(has_function_privilege('authenticated', 'public.get_workspace_payments(uuid)', 'EXECUTE'),
          'authenticated -> get_workspace_payments EXECUTE var');
SELECT ok(has_function_privilege('authenticated', 'public.sync_my_notifications()', 'EXECUTE'),
          'authenticated -> sync_my_notifications EXECUTE var');
SELECT ok(has_function_privilege('authenticated', 'public.mark_notification_read(uuid)', 'EXECUTE'),
          'authenticated -> mark_notification_read EXECUTE var');

SELECT ok(NOT has_function_privilege('anon', 'public.get_workspace_dashboard(uuid)', 'EXECUTE'),
          'anon -> get_workspace_dashboard EXECUTE yok');
SELECT ok(NOT has_function_privilege('anon', 'public.get_workspace_payments(uuid)', 'EXECUTE'),
          'anon -> get_workspace_payments EXECUTE yok');
SELECT ok(NOT has_function_privilege('anon', 'public.sync_my_notifications()', 'EXECUTE'),
          'anon -> sync_my_notifications EXECUTE yok');
SELECT ok(NOT has_function_privilege('anon', 'public.mark_notification_read(uuid)', 'EXECUTE'),
          'anon -> mark_notification_read EXECUTE yok');

-- -----------------------------------------------------------------------------
-- 2. Otomatik Sonraki Ödeme Tarihi (31'i kayması yok, artık yıl, 5 sıklık)
-- -----------------------------------------------------------------------------
SELECT is(
  private.compute_next_due_date('2026-01-31'::date, 'monthly', NULL, '2026-02-10'::date),
  '2026-02-28'::date,
  '31 Ocak çapa → Şubat 2026: 28 Şubat'
);
SELECT is(
  private.compute_next_due_date('2026-01-31'::date, 'monthly', NULL, '2026-03-01'::date),
  '2026-03-31'::date,
  '31 Ocak çapa → Mart 2026: 31 Mart (tarih kayması yok)'
);
SELECT is(
  private.compute_next_due_date('2026-01-31'::date, 'monthly', NULL, '2026-04-01'::date),
  '2026-04-30'::date,
  '31 Ocak çapa → Nisan 2026: 30 Nisan'
);
SELECT is(
  private.compute_next_due_date('2024-02-29'::date, 'annual', NULL, '2025-01-01'::date),
  '2025-02-28'::date,
  '29 Şubat 2024 çapa → 2025: 28 Şubat'
);
SELECT is(
  private.compute_next_due_date('2024-02-29'::date, 'annual', NULL, '2028-01-01'::date),
  '2028-02-29'::date,
  '29 Şubat 2024 çapa → 2028: 29 Şubat (artık yıl korunur)'
);
SELECT throws_ok(
  $$ SELECT private.compute_next_due_date('2026-01-01'::date, 'weekly', NULL, '2026-01-10'::date) $$,
  '22023',
  NULL,
  'Haftalık (weekly) sıklık compute_next_due_date içinde reddedilir'
);
SELECT is(
  private.compute_next_due_date('2026-01-15'::date, 'quarterly', NULL, '2026-02-01'::date),
  '2026-04-15'::date,
  '3 aylık sıklık doğru ilerler'
);
SELECT is(
  private.compute_next_due_date('2026-01-15'::date, 'semi_annual', NULL, '2026-02-01'::date),
  '2026-07-15'::date,
  '6 aylık sıklık doğru ilerler'
);
SELECT is(
  private.compute_next_due_date('2026-11-01'::date, 'monthly', '2026-11-28'::date, '2026-11-26'::date),
  '2026-12-01'::date,
  'Bitiş tarihi girilmiş olsa da sonraki yenileme tarihi normal sıklığa göre hesaplanır'
);
SELECT is(
  private.compute_next_due_date('2026-11-01'::date, 'monthly', '2026-11-20'::date, '2026-11-26'::date),
  '2026-12-01'::date,
  'Bitiş tarihi geçmiş olsa da aktif ödemenin sonraki yenileme tarihi hesaplanmaya devam eder'
);

-- -----------------------------------------------------------------------------
-- 3. Fixture: Ali, Ayşe, Mehmet (Hane + Kişisel)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_ali    uuid := '11111111-1111-1111-1111-111111111111';
  v_ayse   uuid := '22222222-2222-2222-2222-222222222222';
  v_mehmet uuid := '33333333-3333-3333-3333-333333333333';
  v_hane   uuid := 'cccccccc-cccc-cccc-cccc-cccccccccccc';
BEGIN
  INSERT INTO auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_ali,    '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ali3@test.local',    '{"full_name":"Ali"}',    now(), now()),
    (v_ayse,   '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ayse3@test.local',   '{"full_name":"Ayşe"}',   now(), now()),
    (v_mehmet, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mehmet3@test.local', '{"full_name":"Mehmet"}', now(), now());

  INSERT INTO public.workspaces (id, name, type, owner_id)
  VALUES (v_hane, 'Ortak Ev', 'household', v_ali);

  INSERT INTO public.workspace_members (workspace_id, user_id, role)
  VALUES
    (v_hane, v_ali,  'owner'),
    (v_hane, v_ayse, 'member');
END $$;

-- -----------------------------------------------------------------------------
-- 4. 0 TL Kabulü, Negatif Ret, Dashboard Maliyet & 2 Pasta Grafik (İlk 5 + Diğer)
-- -----------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

-- Negatif tutar reddedilir
SELECT throws_ok(
  $$ INSERT INTO public.recurring_payments
       (workspace_id, name, category, amount, frequency, start_date, next_due_date)
     SELECT id, 'Negatif', 'other', -1.00, 'monthly', CURRENT_DATE, CURRENT_DATE
       FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal' $$,
  '23514', NULL, 'Negatif tutar CHECK kısıtı ile reddedilir'
);

-- Haftalık (weekly) sıklık CHECK kısıtı ile reddedilir
SELECT throws_ok(
  $$ INSERT INTO public.recurring_payments
       (workspace_id, name, category, amount, frequency, start_date, next_due_date)
     SELECT id, 'Haftalık Test', 'other', 100.00, 'weekly', CURRENT_DATE, CURRENT_DATE
       FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal' $$,
  '23514', NULL, 'weekly sıklığı CHECK kısıtı ile reddedilir'
);

RESET ROLE;

-- Ali'nin kişisel workspace'ine 9 kayıt ekle:
-- 7 adet >0 TL aktif (ilk 5 + 2 "Diğer ödemeler"), 1 adet 0 TL bitiş tarihli deneme,
-- 1 adet 0 TL bitişsiz ücretsiz, 1 adet süresi dolmuş (Durum A), 1 adet Durum B (devam ediyor ama yenileme bitiş sonrası)
DO $$
DECLARE
  v_ali   uuid := '11111111-1111-1111-1111-111111111111';
  v_ws    uuid;
  v_today date := private.today_tr();
BEGIN
  SELECT id INTO v_ws FROM public.workspaces WHERE owner_id = v_ali AND type = 'personal';

  INSERT INTO public.recurring_payments
    (workspace_id, created_by, name, category, amount, frequency, start_date, next_due_date, end_date, is_active)
  VALUES
    -- Kuruş hassasiyeti + 7 ücretli aktif ödeme (aylık toplam: 1000 + 600 + 400 + 200 + 100 + 0.10 + 0.20 = 2300.30)
    (v_ws, v_ali, 'Kira Payı',    'rent',         1000.00, 'monthly',     v_today, v_today + 5,  NULL,        true),
    (v_ws, v_ali, 'Spor Salonu',  'health',        600.00, 'monthly',     v_today, v_today + 4,  NULL,        true),
    (v_ws, v_ali, 'İnternet',     'utilities',     400.00, 'monthly',     v_today, v_today + 3,  NULL,        true),
    (v_ws, v_ali, 'Netflix',      'streaming',     200.00, 'monthly',     v_today, v_today + 2,  NULL,        true),
    (v_ws, v_ali, 'Sigorta',      'insurance',    1200.00, 'annual',      v_today, v_today + 10, NULL,        true), -- aylık 100.00
    (v_ws, v_ali, 'Bulut A',      'other',           0.10, 'monthly',     v_today, v_today + 6,  NULL,        true),
    (v_ws, v_ali, 'Bulut B',      'other',           0.20, 'monthly',     v_today, v_today + 7,  NULL,        true),
    -- 0 TL ücretsiz deneme (bitiş 3 gün sonra) → active_count'a dahil, grafiklere dahil DEĞİL
    (v_ws, v_ali, 'Spotify Deneme', 'streaming',     0.00, 'monthly',     v_today, v_today,      v_today + 3, true),
    -- 0 TL bitişsiz ücretsiz → active_count'a dahil, bitiş bildirimi YOK
    (v_ws, v_ali, 'Ücretsiz Plan',  'subscription',  0.00, 'monthly',     v_today, v_today + 1,  NULL,        true),
    -- Durum B: devam ediyor (end_date = today + 2) ama sonraki aylık yenileme bitiş sonrası → active_count'a ve maliyete DAHİL (+50.00)
    (v_ws, v_ali, 'Geçici Paket', 'education',      50.00, 'monthly',     v_today - 20, v_today - 20, v_today + 2, true),
    -- Durum A: süresi dolmuş (end_date = today - 1) → active_count ve maliyet HARİÇ
    (v_ws, v_ali, 'Eski Abonelik', 'other',        500.00, 'monthly',     v_today - 40, v_today - 40, v_today - 1, true),
    -- Pasif ödeme → HARİÇ
    (v_ws, v_ali, 'Pasif Paket',  'other',         999.00, 'monthly',     v_today, v_today + 2,  NULL,        false);
END $$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

-- active_count = 11 (7 ücretli + 2 ücretsiz 0 TL + Geçici Paket + Eski Abonelik; yalnızca pasif hariç)
SELECT is(
  (SELECT (public.get_workspace_dashboard(id) ->> 'active_count')::int
     FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal'),
  11,
  'active_count: end_date geçmiş olsa da aktif ödemeler dahil, yalnızca pasif hariç = 11'
);

-- monthly_total = 2300.30 + 50.00 + 500.00 = 2850.30 (0.10 + 0.20 kuruş hatasız!)
SELECT is(
  (SELECT public.get_workspace_dashboard(id) ->> 'monthly_total'
     FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal'),
  '2850.30',
  'monthly_total kuruş hassasiyetiyle 2850.30 (end_date geçmiş aktif dahil, pasif hariç)'
);

-- yearly_total = round(sum(monthly_eq) * 12, 2) = 2850.30 * 12 = 34203.60
SELECT is(
  (SELECT public.get_workspace_dashboard(id) ->> 'yearly_total'
     FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal'),
  '34203.60',
  'yearly_total = round(sum(monthly_eq) * 12, 2) = 34203.60'
);

-- by_payment: ilk 5 (1000, 600, 500, 400, 200) + "Diğer ödemeler" = toplam 6 dilim; 0 TL ödemeler grafik dışı!
SELECT is(
  (SELECT jsonb_array_length(public.get_workspace_dashboard(id) -> 'by_payment')
     FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal'),
  6,
  'by_payment: 9 ücretli ödemeden ilk 5 + Diğer ödemeler = 6 dilim (0 TL hariç)'
);

-- "Diğer ödemeler" toplamı: 100.00 (Sigorta) + 50.00 (Geçici Paket) + 0.10 + 0.20 = 150.30
SELECT is(
  (SELECT elem ->> 'monthly_total'
     FROM public.workspaces w,
          LATERAL jsonb_array_elements(public.get_workspace_dashboard(w.id) -> 'by_payment') elem
    WHERE w.owner_id = '11111111-1111-1111-1111-111111111111'
      AND w.type = 'personal'
      AND (elem ->> 'is_other')::boolean = true),
  '150.30',
  'by_payment Diğer ödemeler dilimi toplamı 150.30'
);

-- end_date geçmiş olsa da Geçici Paket ve Eski Abonelik aktif kalır ve efektif yenileme tarihleri hesaplanır
SELECT ok(
  (SELECT is_active AND effective_next_due_date IS NOT NULL FROM public.get_workspace_payments(
     (SELECT id FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal')
   ) WHERE name = 'Geçici Paket'),
  'Geçici Paket aktif kalır ve sonraki yenileme tarihi hesaplanır'
);
SELECT ok(
  (SELECT is_active AND effective_next_due_date IS NOT NULL FROM public.get_workspace_payments(
     (SELECT id FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal')
   ) WHERE name = 'Eski Abonelik'),
  'Eski Abonelik end_date geçmiş olsa da aktif kalır ve sonraki yenileme tarihi hesaplanır'
);

-- -----------------------------------------------------------------------------
-- 5. Bitiş Tarihi Bildirimleri (3 gün önce, bitiş günü, gecikmiş, değiştirme, pasife alma, silme, bitişsiz)
-- -----------------------------------------------------------------------------
-- Ali sync_my_notifications çağırır → Spotify Deneme (today+3) ve Geçici Paket (today+2) için ending_soon oluşur;
-- Eski Abonelik (today-1) için 7 günlük tamamlama penceresinde ending_today oluşur; Ücretsiz Plan (bitişsiz) için OLUŞMAZ.
SELECT ok(
  public.sync_my_notifications() >= 3,
  'sync_my_notifications okunmamış bildirim sayısını döner'
);

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Spotify Deneme' AND n.kind = 'ending_soon'),
  1::bigint,
  '0 TL bitiş tarihli deneme (3 gün önce) için ending_soon oluştu'
);

-- Tekrar sync'te mükerrer oluşmaz
SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Spotify Deneme' AND n.kind = 'ending_soon'
      AND public.sync_my_notifications() >= 0),
  1::bigint,
  'Tekrar sync_my_notifications mükerrer bildirim oluşturmaz'
);

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Ücretsiz Plan'),
  0::bigint,
  'Bitiş tarihi olmayan 0 TL ödeme için bitiş bildirimi oluşmaz'
);

-- Gecikmiş (today-1) bitiş için 7 günlük tamamlama penceresinde ending_today oluşur
SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Eski Abonelik' AND n.kind = 'ending_today'),
  1::bigint,
  'Auto-pause/gecikme tamamlama: bitişten 1 gün sonra ending_today oluştu'
);

-- Bildirimi okundu işaretle, sonra bitiş tarihini değiştir → okunmuş bile olsa eski bildirim silinir!
SELECT lives_ok(
  $$ SELECT public.mark_notification_read(
       (SELECT n.id FROM public.notifications n
          JOIN public.recurring_payments rp ON rp.id = n.payment_id
         WHERE rp.name = 'Spotify Deneme' AND n.kind = 'ending_soon' LIMIT 1)
     ) $$,
  'Kullanıcı kendi bildirimini okundu işaretleyebilir'
);

UPDATE public.recurring_payments
   SET end_date = end_date + 30
 WHERE name = 'Spotify Deneme';

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Spotify Deneme' AND n.kind IN ('ending_soon', 'ending_today')),
  0::bigint,
  'Bitiş tarihi değiştirildiğinde eski (okunmuş dahil) bitiş bildirimleri tamamen silinir'
);

-- Ödeme pasife alındığında bitiş bildirimleri silinir
UPDATE public.recurring_payments
   SET is_active = false
 WHERE name = 'Geçici Paket';

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Geçici Paket' AND n.kind IN ('ending_soon', 'ending_today')),
  0::bigint,
  'Ödeme pasife alındığında bitiş bildirimleri tamamen silinir'
);

-- Ödeme silindiğinde cascade ile bildirimler silinir
DELETE FROM public.recurring_payments WHERE name = 'Eski Abonelik';

SELECT is(
  (SELECT count(*) FROM public.notifications n
    WHERE n.kind = 'ending_today'
      AND n.user_id = '11111111-1111-1111-1111-111111111111'),
  0::bigint,
  'Ödeme silindiğinde cascade ile bildirimler silinir'
);

-- -----------------------------------------------------------------------------
-- 6. Yetkisiz Erişim ve Hane Alıcı Kuralı
-- -----------------------------------------------------------------------------
-- Mehmet (üye değil) Ali'nin kişisel dashboard ve ödemelerini okuyamaz
SELECT set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
SELECT set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);

SELECT throws_ok(
  $$ SELECT public.get_workspace_dashboard('cccccccc-cccc-cccc-cccc-cccccccccccc') $$,
  '42501', NULL, 'Üye olmayan kullanıcı başka hanenin dashboard özetini okuyamaz'
);
SELECT throws_ok(
  $$ SELECT * FROM public.get_workspace_payments('cccccccc-cccc-cccc-cccc-cccccccccccc') $$,
  '42501', NULL, 'Üye olmayan kullanıcı başka hanenin ödeme listesini okuyamaz'
);

RESET ROLE;

-- Hane bildirimi: assigned_to = Ayşe ise yalnızca Ayşe alır; assigned_to = NULL ise Ali ve Ayşe alır (Mehmet üye değil, almaz)
DO $$
DECLARE
  v_ali   uuid := '11111111-1111-1111-1111-111111111111';
  v_ayse  uuid := '22222222-2222-2222-2222-222222222222';
  v_hane  uuid := 'cccccccc-cccc-cccc-cccc-cccccccccccc';
  v_today date := private.today_tr();
BEGIN
  INSERT INTO public.recurring_payments
    (workspace_id, created_by, assigned_to, name, category, amount, frequency, start_date, next_due_date, end_date, is_active)
  VALUES
    (v_hane, v_ali, v_ayse, 'Hane Deneme Atanmış', 'streaming', 0.00, 'monthly', v_today, v_today, v_today, true),
    (v_hane, v_ali, NULL,   'Hane Deneme Ortak',   'streaming', 0.00, 'monthly', v_today, v_today, v_today, true);

  PERFORM private.generate_ending_notifications(NULL, v_today);
END $$;

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Hane Deneme Atanmış' AND n.kind = 'ending_today'
      AND n.user_id = '22222222-2222-2222-2222-222222222222'),
  1::bigint,
  'Hane atanmış bitiş gününde (ending_today) sorumlu üye (Ayşe) bildirim alır'
);
SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Hane Deneme Atanmış' AND n.kind = 'ending_today'
      AND n.user_id = '11111111-1111-1111-1111-111111111111'),
  0::bigint,
  'Hane atanmış ödemede diğer üye (Ali) bildirim almaz'
);
SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Hane Deneme Ortak' AND n.kind = 'ending_today'),
  2::bigint,
  'Hane sorumlusuz (NULL) ödemede tüm güncel üyeler (Ali ve Ayşe) bildirim alır'
);

-- -----------------------------------------------------------------------------
-- 7. Koşullu pg_cron Testi (cron.job yalnızca pg_cron kurulu ortamda kontrol edilir)
-- -----------------------------------------------------------------------------
SELECT ok(
  CASE
    WHEN to_regclass('cron.job') IS NOT NULL THEN
      (SELECT count(*) = 1 FROM cron.job WHERE jobname = 'cuzdanim_ending_notifications')
    ELSE true
  END,
  'pg_cron mevcut ortamda cuzdanim_ending_notifications tek görev olarak kayıtlı'
);

SELECT * FROM finish();

ROLLBACK;
