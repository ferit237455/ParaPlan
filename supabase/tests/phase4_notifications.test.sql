-- =============================================================================
-- Faz 4A Yaklaşan Ödeme Bildirimleri (payment_due) ve Toplu Okundu pgTAP Testleri
-- =============================================================================
BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SELECT plan(30);

-- -----------------------------------------------------------------------------
-- 1. Fonksiyon EXECUTE İzinleri
-- -----------------------------------------------------------------------------
SELECT ok(NOT has_function_privilege('authenticated', 'private.generate_due_notifications(uuid, date)', 'EXECUTE'),
          'authenticated -> private.generate_due_notifications EXECUTE yok');
SELECT ok(NOT has_function_privilege('anon', 'private.generate_due_notifications(uuid, date)', 'EXECUTE'),
          'anon -> private.generate_due_notifications EXECUTE yok');
SELECT ok(NOT has_function_privilege('authenticated', 'private.generate_all_notifications(uuid, date)', 'EXECUTE'),
          'authenticated -> private.generate_all_notifications EXECUTE yok');
SELECT ok(NOT has_function_privilege('anon', 'private.generate_all_notifications(uuid, date)', 'EXECUTE'),
          'anon -> private.generate_all_notifications EXECUTE yok');

SELECT ok(has_function_privilege('authenticated', 'public.mark_all_notifications_read()', 'EXECUTE'),
          'authenticated -> public.mark_all_notifications_read EXECUTE var');
SELECT ok(NOT has_function_privilege('anon', 'public.mark_all_notifications_read()', 'EXECUTE'),
          'anon -> public.mark_all_notifications_read EXECUTE yok');

-- -----------------------------------------------------------------------------
-- 2. Fixture: Ali, Ayşe, Mehmet + Ortak Hane
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_ali    uuid := '11111111-1111-1111-1111-111111111111';
  v_ayse   uuid := '22222222-2222-2222-2222-222222222222';
  v_mehmet uuid := '33333333-3333-3333-3333-333333333333';
  v_hane   uuid := 'dddddddd-dddd-dddd-dddd-dddddddddddd';
  v_ali_ws uuid;
  v_today  date := private.today_tr();
BEGIN
  INSERT INTO auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_ali,    '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ali4@test.local',    '{"full_name":"Ali"}',    now(), now()),
    (v_ayse,   '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ayse4@test.local',   '{"full_name":"Ayşe"}',   now(), now()),
    (v_mehmet, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mehmet4@test.local', '{"full_name":"Mehmet"}', now(), now());

  INSERT INTO public.workspaces (id, name, type, owner_id)
  VALUES (v_hane, 'Ortak Hane 4', 'household', v_ali);

  INSERT INTO public.workspace_members (workspace_id, user_id, role)
  VALUES
    (v_hane, v_ali,  'owner'),
    (v_hane, v_ayse, 'member');

  SELECT id INTO v_ali_ws FROM public.workspaces WHERE owner_id = v_ali AND type = 'personal';

  -- Kişisel ödemeler (Ali)
  INSERT INTO public.recurring_payments
    (workspace_id, created_by, name, category, amount, frequency, start_date, next_due_date, end_date, is_active)
  VALUES
    (v_ali_ws, v_ali, '4 Gün Sonra',     'utilities',    200.00, 'monthly', v_today, v_today + 4, NULL, true),
    (v_ali_ws, v_ali, '3 Gün Sonra',     'streaming',    150.00, 'monthly', v_today, v_today + 3, NULL, true),
    (v_ali_ws, v_ali, '2 Gün Sonra',     'utilities',    300.00, 'monthly', v_today, v_today + 2, NULL, true),
    (v_ali_ws, v_ali, 'Yarın Ödeme',     'subscription', 100.00, 'monthly', v_today, v_today + 1, NULL, true),
    (v_ali_ws, v_ali, 'Bugün Ödeme',     'rent',        5000.00, 'monthly', v_today, v_today,     NULL, true),
    (v_ali_ws, v_ali, 'Ücretsiz 0 TL',   'subscription',   0.00, 'monthly', v_today, v_today + 2, NULL, true),
    (v_ali_ws, v_ali, 'Pasif Yaklaşan',  'other',        250.00, 'monthly', v_today, v_today + 2, NULL, false);

  -- Hane ödemeleri (Ortak Hane 4)
  INSERT INTO public.recurring_payments
    (workspace_id, created_by, assigned_to, name, category, amount, frequency, start_date, next_due_date, is_active)
  VALUES
    (v_hane, v_ali, v_ayse, 'Hane Atanmış', 'utilities', 400.00, 'monthly', v_today, v_today + 2, true),
    (v_hane, v_ali, NULL,   'Hane Ortak',   'rent',     9000.00, 'monthly', v_today, v_today + 1, true);
END $$;

-- -----------------------------------------------------------------------------
-- 3. payment_due Penceresi, 0 TL Hariç Tutma, Telafi ve Mükerrer Engeli
-- -----------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

-- Ali sync çağırır: 4 kişisel (3g, 2g, 1g, 0g) + 1 hane ortak = 5 payment_due
SELECT is(public.sync_my_notifications(), 5, 'sync_my_notifications Ali için 5 okunmamış payment_due üretir');

-- 4 gün sonraki ödeme için oluşmaz
SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = '4 Gün Sonra' AND n.kind = 'payment_due'),
  0::bigint,
  '4 gün sonraki ödeme için payment_due oluşmaz'
);

-- 3 gün, 2 gün, yarın ve bugün için oluşur
SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name IN ('3 Gün Sonra', '2 Gün Sonra', 'Yarın Ödeme', 'Bugün Ödeme')
      AND n.kind = 'payment_due'),
  4::bigint,
  '3 gün önce, 2 gün önce, yarın ve bugün ödemeleri için payment_due oluşur'
);

-- 0 TL ödeme için payment_due oluşmaz
SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Ücretsiz 0 TL' AND n.kind = 'payment_due'),
  0::bigint,
  '0 TL ücretsiz ödeme için payment_due oluşmaz'
);

-- Pasif ödeme için payment_due oluşmaz
SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Pasif Yaklaşan'),
  0::bigint,
  'Pasif ödeme için payment_due oluşmaz'
);

-- Tekrar sync çağrısı mükerrer oluşturmaz
SELECT is(public.sync_my_notifications(), 5, 'Tekrar sync_my_notifications mükerrer kayıt oluşturmaz');

-- payment_overdue asla üretilmez
SELECT is(
  (SELECT count(*) FROM public.notifications WHERE kind = 'payment_overdue'),
  0::bigint,
  'payment_overdue (gecikti varsayımı) asla oluşturulmaz'
);

-- -----------------------------------------------------------------------------
-- 4. Hane Alıcı Kuralı (assigned_to vs NULL)
-- -----------------------------------------------------------------------------
-- Ali, Ayşe'ye atanmış ödemeden bildirim almaz
SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Hane Atanmış' AND n.user_id = '11111111-1111-1111-1111-111111111111'),
  0::bigint,
  'Hane atanmış ödemede diğer üye (Ali) payment_due almaz'
);

-- Ayşe sync çağırır → Hane Atanmış + Hane Ortak = 2 bildirim alır
SELECT set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
SELECT set_config('request.jwt.claims', '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}', true);

SELECT is(public.sync_my_notifications(), 2, 'Ayşe hane atanmış + hane ortak için 2 payment_due alır');

-- Mehmet (üye değil) hane bildirimi almaz
SELECT set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
SELECT set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);

SELECT is(public.sync_my_notifications(), 0, 'Hane üyesi olmayan Mehmet 0 bildirim alır');

-- -----------------------------------------------------------------------------
-- 5. Toplu Okundu İşaretleme (mark_all_notifications_read) + İzolasyon
-- -----------------------------------------------------------------------------
-- Ali önce 1 bildirimi tek tek okundu işaretlesin (eski read_at zaman damgası)
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

SELECT lives_ok(
  $$ SELECT public.mark_notification_read(
       (SELECT n.id FROM public.notifications n
          JOIN public.recurring_payments rp ON rp.id = n.payment_id
         WHERE rp.name = '3 Gün Sonra' AND n.kind = 'payment_due' LIMIT 1)
     ) $$,
  'Ali tek bir payment_due bildirimini okundu işaretler'
);

RESET ROLE;

-- Tek okunmuş bildirimin read_at değerini 1 saat geriye çekerek değişmediğini kanıtla
UPDATE public.notifications n
   SET read_at = now() - INTERVAL '1 hour'
  FROM public.recurring_payments rp
 WHERE rp.id = n.payment_id
   AND rp.name = '3 Gün Sonra'
   AND n.user_id = '11111111-1111-1111-1111-111111111111';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

-- Ali'nin kalan 4 okunmamış bildirimi toplu okundu işaretlenir
SELECT is(public.mark_all_notifications_read(), 4, 'mark_all_notifications_read yalnızca 4 okunmamış bildirimi günceller');

-- İkinci çağrıda 0 satır güncellenir
SELECT is(public.mark_all_notifications_read(), 0, 'Tüm bildirimler okunmuşken mark_all_notifications_read 0 döner');

-- Daha önce okunmuş bildirimin read_at zaman damgası korunmuştur (< now() - 30 min)
SELECT ok(
  (SELECT n.read_at < now() - INTERVAL '30 minutes'
     FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = '3 Gün Sonra'
      AND n.user_id = '11111111-1111-1111-1111-111111111111'),
  'Zaten okunmuş bildirimin read_at zaman damgası tekrar güncellenmez'
);

-- Ayşe'nin 2 okunmamış bildirimi Ali'nin toplu işleminden etkilenmemiştir
SELECT set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
SELECT set_config('request.jwt.claims', '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}', true);

SELECT is(
  (SELECT count(*) FROM public.notifications WHERE read_at IS NULL),
  2::bigint,
  'Ali''nin mark_all_notifications_read çağrısı Ayşe''nin bildirimlerini etkilemez'
);

-- -----------------------------------------------------------------------------
-- 6. Reconcile Temizliği: Tarih, Sıklık, Tutar (0 TL), Pasife Alma ve Silme
-- -----------------------------------------------------------------------------
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

-- Okunmuş olan '3 Gün Sonra' ödemesinin tarihi değişince okunmuş bildirimi bile silinir!
UPDATE public.recurring_payments
   SET next_due_date = next_due_date + 10
 WHERE name = '3 Gün Sonra';

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = '3 Gün Sonra' AND n.kind = 'payment_due'),
  0::bigint,
  'Tarih değişince okunmuş bile olsa eski payment_due bildirimi silinir'
);

-- '2 Gün Sonra' ödemesinin sıklığı (monthly → annual, start_date/next_due_date eski çapa gibi) ve pasife alma temizliği
UPDATE public.recurring_payments
   SET is_active = false
 WHERE name = '2 Gün Sonra';

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = '2 Gün Sonra' AND n.kind = 'payment_due'),
  0::bigint,
  'Pasife alınan ödemenin payment_due bildirimi (okunmuş/okunmamış) silinir'
);

-- 'Yarın Ödeme' 0 TL ücretsiz yapılınca payment_due bildirimi silinir
UPDATE public.recurring_payments
   SET amount = 0.00
 WHERE name = 'Yarın Ödeme';

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Yarın Ödeme' AND n.kind = 'payment_due'),
  0::bigint,
  'Tutar 0 TL yapıldığında payment_due bildirimi silinir'
);

-- 'Bugün Ödeme' silinince cascade ile bildirimi silinir
DELETE FROM public.recurring_payments WHERE name = 'Bugün Ödeme';

SELECT is(
  (SELECT count(*) FROM public.notifications n
    WHERE n.user_id = '11111111-1111-1111-1111-111111111111'
      AND n.workspace_id = (SELECT id FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal')
      AND n.kind = 'payment_due'),
  0::bigint,
  'Ödeme silinince cascade ile payment_due bildirimi silinir'
);

-- Sıklık değişimi testi (geçmiş çapa tarihli ödeme: monthly iken efektif vade today+2, quarterly olunca değişir)
RESET ROLE;
DO $$
DECLARE
  v_ali    uuid := '11111111-1111-1111-1111-111111111111';
  v_ali_ws uuid;
  v_today  date := private.today_tr();
  v_anchor date := (v_today + 2 - INTERVAL '1 month')::date;
BEGIN
  SELECT id INTO v_ali_ws FROM public.workspaces WHERE owner_id = v_ali AND type = 'personal';
  INSERT INTO public.recurring_payments
    (workspace_id, created_by, name, category, amount, frequency, start_date, next_due_date, is_active)
  VALUES
    (v_ali_ws, v_ali, 'Sıklık Testi', 'utilities', 180.00, 'monthly', v_anchor, v_anchor, true);

  PERFORM private.generate_due_notifications(v_ali, v_today);
END $$;

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Sıklık Testi' AND n.kind = 'payment_due'),
  1::bigint,
  'Geçmiş çapa tarihli ödemede efektif vade için payment_due oluşur'
);

UPDATE public.recurring_payments
   SET frequency = 'quarterly'
 WHERE name = 'Sıklık Testi';

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Sıklık Testi' AND n.kind = 'payment_due'),
  0::bigint,
  'Sıklık değişip efektif vade kaydığında eski payment_due bildirimi silinir'
);

-- Atanan üye değiştiğinde (Ayşe → Ali) Ayşe'nin payment_due bildirimi silinir
UPDATE public.recurring_payments
   SET assigned_to = '11111111-1111-1111-1111-111111111111'
 WHERE name = 'Hane Atanmış';

SELECT is(
  (SELECT count(*) FROM public.notifications n
     JOIN public.recurring_payments rp ON rp.id = n.payment_id
    WHERE rp.name = 'Hane Atanmış'
      AND n.user_id = '22222222-2222-2222-2222-222222222222'),
  0::bigint,
  'Atanan üye değiştiğinde eski üyenin (Ayşe) payment_due bildirimi silinir'
);

-- -----------------------------------------------------------------------------
-- 7. Koşullu pg_cron Tek Görev ve Genişletilmiş Komut Doğrulaması
-- -----------------------------------------------------------------------------
SELECT ok(
  CASE
    WHEN to_regclass('cron.job') IS NOT NULL THEN
      (SELECT count(*) = 1
         FROM cron.job
        WHERE jobname LIKE 'cuzdanim_%')
    ELSE true
  END,
  'pg_cron mevcut ortamda yalnızca tek bir cuzdanim cron görevi var'
);

SELECT ok(
  CASE
    WHEN to_regclass('cron.job') IS NOT NULL THEN
      (SELECT command = 'SELECT private.generate_all_notifications();'
         FROM cron.job
        WHERE jobname = 'cuzdanim_ending_notifications')
    ELSE true
  END,
  'Mevcut cron görevi generate_all_notifications() çağıracak şekilde genişletildi'
);

SELECT * FROM finish();

ROLLBACK;
