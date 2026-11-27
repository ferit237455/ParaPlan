-- =============================================================================
-- Faz 5A Hane (Household) RPC'leri, Güvenlik, Yetki ve L2 Tutarlılık pgTAP Testleri
-- =============================================================================
BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SELECT plan(74);

-- -----------------------------------------------------------------------------
-- 1. Fonksiyon EXECUTE İzinleri (private kapalı, public yalnız authenticated)
-- -----------------------------------------------------------------------------
SELECT ok(NOT has_function_privilege('authenticated', 'private.enforce_workspace_owner_consistency()', 'EXECUTE'),
          'authenticated -> private.enforce_workspace_owner_consistency EXECUTE yok');
SELECT ok(NOT has_function_privilege('anon', 'private.enforce_workspace_owner_consistency()', 'EXECUTE'),
          'anon -> private.enforce_workspace_owner_consistency EXECUTE yok');

SELECT ok(has_function_privilege('authenticated', 'public.create_household(text)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.create_household(text)', 'EXECUTE'),
          'create_household yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.join_household_by_code(text)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.join_household_by_code(text)', 'EXECUTE'),
          'join_household_by_code yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.get_join_code(uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.get_join_code(uuid)', 'EXECUTE'),
          'get_join_code yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.regenerate_join_code(uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.regenerate_join_code(uuid)', 'EXECUTE'),
          'regenerate_join_code yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.disable_join_code(uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.disable_join_code(uuid)', 'EXECUTE'),
          'disable_join_code yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.leave_household(uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.leave_household(uuid)', 'EXECUTE'),
          'leave_household yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.remove_member(uuid, uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.remove_member(uuid, uuid)', 'EXECUTE'),
          'remove_member yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.set_member_role(uuid, uuid, text)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.set_member_role(uuid, uuid, text)', 'EXECUTE'),
          'set_member_role yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.transfer_ownership(uuid, uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.transfer_ownership(uuid, uuid)', 'EXECUTE'),
          'transfer_ownership yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.close_household(uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.close_household(uuid)', 'EXECUTE'),
          'close_household yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.get_my_households()', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.get_my_households()', 'EXECUTE'),
          'get_my_households yalnızca authenticated');
SELECT ok(has_function_privilege('authenticated', 'public.get_household_detail(uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.get_household_detail(uuid)', 'EXECUTE'),
          'get_household_detail yalnızca authenticated');

-- -----------------------------------------------------------------------------
-- 2. Fixture: Ali, Ayşe, Mehmet, Zeynep, Dışarıdaki (Can)
-- -----------------------------------------------------------------------------
DO $$
BEGIN
  INSERT INTO auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  VALUES
    ('a1111111-1111-1111-1111-111111111111', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ali5@test.local',    '{"full_name":"Ali Yılmaz"}',   now(), now()),
    ('a2222222-2222-2222-2222-222222222222', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ayse5@test.local',   '{"full_name":"Ayşe Demir"}',   now(), now()),
    ('a3333333-3333-3333-3333-333333333333', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mehmet5@test.local', '{"full_name":"Mehmet Kaya"}',  now(), now()),
    ('a4444444-4444-4444-4444-444444444444', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'zeynep5@test.local', '{"full_name":"Zeynep Arslan"}',now(), now()),
    ('a5555555-5555-5555-5555-555555555555', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'can5@test.local',    '{"full_name":"Can Öztürk"}',   now(), now());
END $$;

-- Test boyunca oluşturulan ID/kodları saklamak için geçici tablo
CREATE TEMP TABLE _t5 (k text PRIMARY KEY, v text);
GRANT ALL ON TABLE _t5 TO authenticated;

-- -----------------------------------------------------------------------------
-- 3. Hane Oluşturma ve İlk Kod
-- -----------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"a1111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

SELECT throws_ok(
  $$ SELECT public.create_household('   ') $$,
  '22023',
  NULL,
  'Boş hane adı reddedilir'
);

DO $$
DECLARE
  v_res jsonb;
BEGIN
  v_res := public.create_household('  Aile Evi  ');
  INSERT INTO _t5 VALUES ('ws_id', v_res->>'workspace_id'), ('code1', v_res->>'code');
END $$;

SELECT ok(
  (SELECT v FROM _t5 WHERE k = 'code1') ~ '^[A-HJKMNP-Z2-9]{12}$',
  'create_household geçerli 12 karakterli kod üretir'
);

SELECT is(
  public.get_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')),
  (SELECT v FROM _t5 WHERE k = 'code1'),
  'Owner get_join_code ile aktif kodu görüntüleyebilir'
);

-- Kişisel workspace için get_join_code reddedilir
SELECT throws_ok(
  $$ SELECT public.get_join_code((SELECT id FROM public.workspaces WHERE owner_id = 'a1111111-1111-1111-1111-111111111111' AND type = 'personal')) $$,
  '42501',
  NULL,
  'Kişisel workspace için get_join_code reddedilir'
);

-- -----------------------------------------------------------------------------
-- 4. Katılım Koduyla Katılım (Tireli/Küçük Harf Normalize, Tekrar Katılım, Hız Sınırı)
-- -----------------------------------------------------------------------------
SELECT set_config('request.jwt.claim.sub', 'a2222222-2222-2222-2222-222222222222', true);
SELECT set_config('request.jwt.claims', '{"sub":"a2222222-2222-2222-2222-222222222222","role":"authenticated"}', true);

-- Ayşe tireli ve küçük harfli kodla katılır
SELECT is(
  (public.join_household_by_code(
    lower(substr((SELECT v FROM _t5 WHERE k = 'code1'), 1, 4) || '-' ||
          substr((SELECT v FROM _t5 WHERE k = 'code1'), 5, 4) || '-' ||
          substr((SELECT v FROM _t5 WHERE k = 'code1'), 9, 4))
  ))->>'status',
  'joined',
  'Ayşe tireli/küçük harfli geçerli kodla haneye katılır'
);

-- Ayşe aynı kodla tekrar katılırsa already_member döner
SELECT is(
  (public.join_household_by_code((SELECT v FROM _t5 WHERE k = 'code1')))->>'status',
  'already_member',
  'Aynı kullanıcının tekrar katılımı already_member döner'
);

-- Ayşe (member) kodu göremez ve yönetemez
SELECT is(
  (SELECT count(*) FROM public.household_join_codes WHERE workspace_id = (SELECT v::uuid FROM _t5 WHERE k = 'ws_id')),
  0::bigint,
  'Member household_join_codes tablosundan 0 satır görür (RLS)'
);
SELECT throws_ok(
  $$ SELECT public.get_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  '42501',
  NULL,
  'Member get_join_code çağıramaz'
);
SELECT throws_ok(
  $$ SELECT public.regenerate_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  '42501',
  NULL,
  'Member regenerate_join_code çağıramaz'
);
SELECT throws_ok(
  $$ SELECT public.disable_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  '42501',
  NULL,
  'Member disable_join_code çağıramaz'
);

-- Can (dışarıdaki kullanıcı) 5 hatalı deneme sonrası 6. denemede rate_limited alır
SELECT set_config('request.jwt.claim.sub', 'a5555555-5555-5555-5555-555555555555', true);
SELECT set_config('request.jwt.claims', '{"sub":"a5555555-5555-5555-5555-555555555555","role":"authenticated"}', true);

SELECT is((public.join_household_by_code('AAAA-AAAA-AAAA'))->>'status', 'invalid_code', 'Geçersiz kod 1. deneme invalid_code');
SELECT is((public.join_household_by_code('BBBB-BBBB-BBBB'))->>'status', 'invalid_code', 'Geçersiz kod 2. deneme invalid_code');
SELECT is((public.join_household_by_code('CCCC-CCCC-CCCC'))->>'status', 'invalid_code', 'Geçersiz kod 3. deneme invalid_code');
SELECT is((public.join_household_by_code('DDDD-DDDD-DDDD'))->>'status', 'invalid_code', 'Geçersiz kod 4. deneme invalid_code');
SELECT is((public.join_household_by_code('EEEE-EEEE-EEEE'))->>'status', 'invalid_code', 'Geçersiz kod 5. deneme invalid_code');
SELECT is((public.join_household_by_code((SELECT v FROM _t5 WHERE k = 'code1')))->>'status', 'rate_limited', '6. deneme geçerli kod olsa bile rate_limited döner');

-- Üye olmayan Can hane detayını göremez
SELECT throws_ok(
  $$ SELECT public.get_household_detail((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  '42501',
  NULL,
  'Üye olmayan kullanıcı get_household_detail çağıramaz'
);

-- -----------------------------------------------------------------------------
-- 5. Kod Yenileme ve Devre Dışı Bırakma (Owner-only)
-- -----------------------------------------------------------------------------
SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"a1111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

DO $$
DECLARE
  v_new_code text;
BEGIN
  v_new_code := public.regenerate_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'));
  INSERT INTO _t5 VALUES ('code2', v_new_code);
END $$;

SELECT isnt(
  (SELECT v FROM _t5 WHERE k = 'code2'),
  (SELECT v FROM _t5 WHERE k = 'code1'),
  'regenerate_join_code yeni bir kod üretir'
);

-- Mehmet eski (devre dışı) kodla katılamaz (invalid_code), yeni kodla katılır
SELECT set_config('request.jwt.claim.sub', 'a3333333-3333-3333-3333-333333333333', true);
SELECT set_config('request.jwt.claims', '{"sub":"a3333333-3333-3333-3333-333333333333","role":"authenticated"}', true);

SELECT is(
  (public.join_household_by_code((SELECT v FROM _t5 WHERE k = 'code1')))->>'status',
  'invalid_code',
  'Eski pasif kod invalid_code döner (pasif/geçersiz ayrımı sızdırılmaz)'
);
SELECT is(
  (public.join_household_by_code((SELECT v FROM _t5 WHERE k = 'code2')))->>'status',
  'joined',
  'Mehmet yeni kodla haneye katılır'
);

-- Zeynep de yeni kodla katılır
SELECT set_config('request.jwt.claim.sub', 'a4444444-4444-4444-4444-444444444444', true);
SELECT set_config('request.jwt.claims', '{"sub":"a4444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
SELECT is(
  (public.join_household_by_code((SELECT v FROM _t5 WHERE k = 'code2')))->>'status',
  'joined',
  'Zeynep yeni kodla haneye katılır'
);

-- Ali kodu devre dışı bırakır -> get_join_code NULL döner
SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"a1111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

SELECT lives_ok(
  $$ SELECT public.disable_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  'Owner disable_join_code çağırabilir'
);
SELECT is(
  public.get_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')),
  NULL::text,
  'Devre dışı bırakma sonrası get_join_code NULL döner'
);

-- -----------------------------------------------------------------------------
-- 6. Rol Yönetimi, Admin Yetki Sınırları ve Üye Çıkarma / Ayrılma
-- -----------------------------------------------------------------------------
-- Ali Ayşe'yi ve Mehmet'i admin yapar; owner rolü atamaya çalışırsa reddedilir
SELECT lives_ok(
  $$ SELECT public.set_member_role((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a2222222-2222-2222-2222-222222222222', 'admin') $$,
  'Owner üyeyi admin yapabilir'
);
SELECT lives_ok(
  $$ SELECT public.set_member_role((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a3333333-3333-3333-3333-333333333333', 'admin') $$,
  'Owner ikinci üyeyi admin yapabilir'
);
SELECT throws_ok(
  $$ SELECT public.set_member_role((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a4444444-4444-4444-4444-444444444444', 'owner') $$,
  '22023',
  NULL,
  'set_member_role ile owner rolü atanamaz'
);

-- Ayşe (admin) hane adını değiştirebilir (mevcut RLS w_upd)
SELECT set_config('request.jwt.claim.sub', 'a2222222-2222-2222-2222-222222222222', true);
SELECT set_config('request.jwt.claims', '{"sub":"a2222222-2222-2222-2222-222222222222","role":"authenticated"}', true);

SELECT lives_ok(
  $$ UPDATE public.workspaces SET name = 'Yeni Aile Evi' WHERE id = (SELECT v::uuid FROM _t5 WHERE k = 'ws_id') $$,
  'Admin hane adını değiştirebilir'
);

-- Admin kodu göremez, rol değiştiremez, başka admini veya owner'ı çıkaramaz
SELECT throws_ok(
  $$ SELECT public.get_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  '42501',
  NULL,
  'Admin get_join_code çağıramaz'
);
SELECT throws_ok(
  $$ SELECT public.set_member_role((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a4444444-4444-4444-4444-444444444444', 'admin') $$,
  '42501',
  NULL,
  'Admin set_member_role çağıramaz'
);
SELECT throws_ok(
  $$ SELECT public.remove_member((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a3333333-3333-3333-3333-333333333333') $$,
  '42501',
  NULL,
  'Admin başka bir admini çıkaramaz'
);
SELECT throws_ok(
  $$ SELECT public.remove_member((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a1111111-1111-1111-1111-111111111111') $$,
  '42501',
  NULL,
  'Admin owner''ı çıkaramaz'
);

-- -----------------------------------------------------------------------------
-- 7. Ödeme + Bildirim + Analizler (get_my_households & get_household_detail)
-- -----------------------------------------------------------------------------
-- Ayşe haneye 5 ödeme ekler: 1 Zeynep'e atanmış (300 TL/ay), 1 ortak (600 TL/3ay = 200 TL/ay),
-- 1 ücretsiz 0 TL, 1 pasif (400 TL/ay), 1 süresi dolmuş (500 TL/ay)
DO $$
DECLARE
  v_today date := (now() AT TIME ZONE 'Europe/Istanbul')::date;
  v_ws    uuid := (SELECT v::uuid FROM _t5 WHERE k = 'ws_id');
BEGIN
  INSERT INTO public.recurring_payments
    (workspace_id, assigned_to, name, category, amount, frequency, start_date, next_due_date, end_date, is_active)
  VALUES
    (v_ws, 'a4444444-4444-4444-4444-444444444444', 'İnternet',     'utilities',    300.00, 'monthly',   v_today,     v_today + 2, NULL,        true),
    (v_ws, NULL,                                   'Elektrik',     'utilities',    600.00, 'quarterly', v_today,     v_today + 1, NULL,        true),
    (v_ws, NULL,                                   'Deneme',       'subscription',   0.00, 'monthly',   v_today,     v_today + 2, NULL,        true),
    (v_ws, NULL,                                   'Pasif Gider',  'other',        400.00, 'monthly',   v_today,     v_today + 2, NULL,        false),
    (v_ws, NULL,                                   'Eski Abonelik','streaming',    500.00, 'monthly',   v_today - 40,v_today - 20, v_today - 10, true);
END $$;

-- Zeynep sync çalıştırır -> 2 bildirim alır (İnternet + Elektrik)
SELECT set_config('request.jwt.claim.sub', 'a4444444-4444-4444-4444-444444444444', true);
SELECT set_config('request.jwt.claims', '{"sub":"a4444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
SELECT is(public.sync_my_notifications(), 2, 'Zeynep hane ödemeleri için 2 bildirim alır');

-- get_my_households & get_household_detail aylık toplamları (300 + 200 + 500 = 1000.00; pasif hariç, end_date geçmiş aktif dahil, 0 TL grafik dışı)
SELECT is(
  (SELECT monthly_total FROM public.get_my_households() WHERE id = (SELECT v::uuid FROM _t5 WHERE k = 'ws_id')),
  '1000.00',
  'get_my_households aylık eşdeğer toplamı doğru hesaplar (1000.00)'
);
SELECT is(
  (public.get_household_detail((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')))->>'monthly_total',
  '1000.00',
  'get_household_detail aylık toplamı doğru (1000.00)'
);
SELECT is(
  jsonb_array_length((public.get_household_detail((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')))->'assignee_breakdown'),
  2,
  'assignee_breakdown atanmış üye ve ortak satırını ayrı gösterir'
);
SELECT is(
  ((public.get_household_detail((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')))->>'active_payment_count')::integer,
  4,
  'get_household_detail pasif ödemeyi dışlar, end_date geçmiş aktif ödemeyi dahil eder'
);
SELECT throws_ok(
  $$ SELECT public.get_household_detail((SELECT id FROM public.workspaces WHERE owner_id = 'a4444444-4444-4444-4444-444444444444' AND type = 'personal')) $$,
  '42501',
  NULL,
  'get_household_detail kişisel workspace ID ile çağrıldığında reddedilir'
);

-- Admin Ayşe, member Zeynep'i çıkarır -> Zeynep'in assigned_to NULL olur, bildirimleri silinir, erişimi kesilir
SELECT set_config('request.jwt.claim.sub', 'a2222222-2222-2222-2222-222222222222', true);
SELECT set_config('request.jwt.claims', '{"sub":"a2222222-2222-2222-2222-222222222222","role":"authenticated"}', true);

SELECT lives_ok(
  $$ SELECT public.remove_member((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a4444444-4444-4444-4444-444444444444') $$,
  'Admin member rolündeki Zeynep''i çıkarabilir'
);
SELECT is(
  (SELECT assigned_to FROM public.recurring_payments WHERE workspace_id = (SELECT v::uuid FROM _t5 WHERE k = 'ws_id') AND name = 'İnternet'),
  NULL::uuid,
  'Çıkarılan üyenin atanmış ödemesinde assigned_to NULL olur'
);

SELECT set_config('request.jwt.claim.sub', 'a4444444-4444-4444-4444-444444444444', true);
SELECT set_config('request.jwt.claims', '{"sub":"a4444444-4444-4444-4444-444444444444","role":"authenticated"}', true);
SELECT is(
  (SELECT count(*) FROM public.notifications WHERE workspace_id = (SELECT v::uuid FROM _t5 WHERE k = 'ws_id')),
  0::bigint,
  'Çıkarılan üyenin o haneye ait bildirimleri temizlenir'
);
SELECT throws_ok(
  $$ SELECT public.get_household_detail((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  '42501',
  NULL,
  'Çıkarılan üye artık hane detayına erişemez'
);

-- Owner Ali kendisini remove_member ile çıkaramaz; ama admin rolündeki Mehmet'i çıkarabilir
SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"a1111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
SELECT throws_ok(
  $$ SELECT public.remove_member((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a1111111-1111-1111-1111-111111111111') $$,
  '22023',
  NULL,
  'Owner kendisini remove_member ile çıkaramaz'
);
SELECT lives_ok(
  $$ SELECT public.remove_member((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a3333333-3333-3333-3333-333333333333') $$,
  'Owner admin rolündeki Mehmet''i çıkarabilir'
);

-- Mehmet tekrar katılıp bu kez kendi ayrılır (leave_household doğrulaması)
SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"a1111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
DO $$
DECLARE
  v_rejoin_code text;
BEGIN
  v_rejoin_code := public.regenerate_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'));
  INSERT INTO _t5 VALUES ('code3', v_rejoin_code);
END $$;

SELECT set_config('request.jwt.claim.sub', 'a3333333-3333-3333-3333-333333333333', true);
SELECT set_config('request.jwt.claims', '{"sub":"a3333333-3333-3333-3333-333333333333","role":"authenticated"}', true);
SELECT is(
  (public.join_household_by_code((SELECT v FROM _t5 WHERE k = 'code3')))->>'status',
  'joined',
  'Çıkarılan Mehmet geçerli kodla tekrar katılabilir'
);
SELECT lives_ok(
  $$ SELECT public.leave_household((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  'Üye haneden kendi ayrılabilir'
);

-- -----------------------------------------------------------------------------
-- 8. Owner Ayrılma Engeli, Sahiplik Devri, L2 Tutarlılık ve Hane Kapatma
-- -----------------------------------------------------------------------------
SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"a1111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

SELECT throws_ok(
  $$ SELECT public.leave_household((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  '42501',
  NULL,
  'Owner devretmeden haneden ayrılamaz'
);

-- Kişisel workspace close_household ile silinemez
SELECT throws_ok(
  $$ SELECT public.close_household((SELECT id FROM public.workspaces WHERE owner_id = 'a1111111-1111-1111-1111-111111111111' AND type = 'personal')) $$,
  '42501',
  NULL,
  'Kişisel workspace close_household ile silinemez'
);

-- Ali sahipliği Ayşe'ye devreder
SELECT lives_ok(
  $$ SELECT public.transfer_ownership((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a2222222-2222-2222-2222-222222222222') $$,
  'Owner sahipliği mevcut üye Ayşe''ye devredebilir'
);

-- Devir sonrası Ali (artık admin) kodu göremez; yeni owner Ayşe yeni kod üretebilir
SELECT throws_ok(
  $$ SELECT public.get_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  '42501',
  NULL,
  'Sahiplik devri sonrası eski owner (admin) kodu göremez'
);

SELECT set_config('request.jwt.claim.sub', 'a2222222-2222-2222-2222-222222222222', true);
SELECT set_config('request.jwt.claims', '{"sub":"a2222222-2222-2222-2222-222222222222","role":"authenticated"}', true);
SELECT ok(
  public.regenerate_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) ~ '^[A-HJKMNP-Z2-9]{12}$',
  'Yeni owner Ayşe katılım kodu üretebilir'
);

-- Eski owner Ali artık haneden ayrılabilir
SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"a1111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
SELECT lives_ok(
  $$ SELECT public.leave_household((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  'Devir sonrası eski owner (admin) haneden ayrılabilir'
);

-- -----------------------------------------------------------------------------
-- 9. 10 Hane Sahipliği Sınırı ve 20 Üye Sınırı
-- -----------------------------------------------------------------------------
-- Ali 10 hane oluşturur, 11. hane reddedilir
DO $$
DECLARE
  v_i integer;
BEGIN
  FOR v_i IN 1..10 LOOP
    PERFORM public.create_household('Ali Hane ' || v_i);
  END LOOP;
END $$;

SELECT throws_ok(
  $$ SELECT public.create_household('Ali Hane 11') $$,
  'P0001',
  NULL,
  '11. hane oluşturma 10 hane sınırı nedeniyle reddedilir'
);

-- Hedef kullanıcı (Ali) zaten 10 hanenin sahibiyken transfer_ownership ile 11. hane devredilemez
SELECT set_config('request.jwt.claim.sub', 'a2222222-2222-2222-2222-222222222222', true);
SELECT set_config('request.jwt.claims', '{"sub":"a2222222-2222-2222-2222-222222222222","role":"authenticated"}', true);
DO $$
DECLARE
  v_code text;
BEGIN
  v_code := public.get_join_code((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'));
  INSERT INTO _t5 VALUES ('ws_code_for_ali', v_code);
END $$;

SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"a1111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
SELECT is(
  (public.join_household_by_code((SELECT v FROM _t5 WHERE k = 'ws_code_for_ali')))->>'status',
  'joined',
  '10 hane sahibi Ali başka bir haneye üye olarak katılabilir'
);

SELECT set_config('request.jwt.claim.sub', 'a2222222-2222-2222-2222-222222222222', true);
SELECT set_config('request.jwt.claims', '{"sub":"a2222222-2222-2222-2222-222222222222","role":"authenticated"}', true);
SELECT throws_ok(
  $$ SELECT public.transfer_ownership((SELECT v::uuid FROM _t5 WHERE k = 'ws_id'), 'a1111111-1111-1111-1111-111111111111') $$,
  'P0001',
  NULL,
  'Hedef kullanıcı zaten 10 hanenin sahibiyse transfer_ownership reddedilir'
);

-- Testin 20 üye bölümü için Ali tekrar bu haneden ayrılır (Ayşe tek kalsın)
SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"a1111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
SELECT lives_ok(
  $$ SELECT public.leave_household((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  'Ali 10 hane devir testi sonrası haneden ayrılır'
);

-- 24 saatte 20 başarısız deneme sınırı (son 15 dk = 0, son 24 saat = 20 -> rate_limited)
RESET ROLE;
DO $$
DECLARE
  v_i integer;
BEGIN
  INSERT INTO auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  VALUES ('a8888888-8888-8888-8888-888888888888', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rate24@test.local', '{}', now(), now());

  FOR v_i IN 1..20 LOOP
    INSERT INTO public.join_code_attempts (user_id, success, attempted_at)
    VALUES ('a8888888-8888-8888-8888-888888888888', false, now() - INTERVAL '30 minutes' - (v_i || ' minutes')::interval);
  END LOOP;
END $$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'a8888888-8888-8888-8888-888888888888', true);
SELECT set_config('request.jwt.claims', '{"sub":"a8888888-8888-8888-8888-888888888888","role":"authenticated"}', true);
SELECT is(
  (public.join_household_by_code((SELECT v FROM _t5 WHERE k = 'ws_code_for_ali')))->>'status',
  'rate_limited',
  '24 saatte 20 başarısız deneme sonrası (son 15 dk 0 olsa da) rate_limited döner'
);

-- 20 üye sınırı testi (Ayşe'nin hanesinde 19 ek üye -> 20 dolu -> 21. reddedilir)
RESET ROLE;
DO $$
DECLARE
  v_ws   uuid := (SELECT v::uuid FROM _t5 WHERE k = 'ws_id');
  v_i    integer;
  v_uid  uuid;
  v_code text;
BEGIN
  SELECT code INTO v_code FROM public.household_join_codes WHERE workspace_id = v_ws AND is_active = true;
  INSERT INTO _t5 VALUES ('full_code', v_code);

  FOR v_i IN 1..19 LOOP
    v_uid := gen_random_uuid();
    INSERT INTO auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
    VALUES (v_uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'u' || v_i || '@full.local', '{}', now(), now());
    INSERT INTO public.workspace_members (workspace_id, user_id, role)
    VALUES (v_ws, v_uid, 'member');
  END LOOP;

  -- 21. aday kullanıcı
  v_uid := 'a9999999-9999-9999-9999-999999999999';
  INSERT INTO auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  VALUES (v_uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'u21@full.local', '{}', now(), now());
END $$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'a9999999-9999-9999-9999-999999999999', true);
SELECT set_config('request.jwt.claims', '{"sub":"a9999999-9999-9999-9999-999999999999","role":"authenticated"}', true);
SELECT is(
  (public.join_household_by_code((SELECT v FROM _t5 WHERE k = 'full_code')))->>'status',
  'household_full',
  '20 üye doluyken 21. katılım household_full döner'
);

-- -----------------------------------------------------------------------------
-- 10. L2 Constraint Trigger Doğrulaması + Haneyi Kapatma (Cascade)
-- -----------------------------------------------------------------------------
RESET ROLE;

-- L2: Tutarsız owner_id güncellemesi constraint kontrolünde anında reddedilir
SELECT throws_ok(
  $$
    UPDATE public.workspaces
       SET owner_id = 'a1111111-1111-1111-1111-111111111111'
     WHERE id = (SELECT v::uuid FROM _t5 WHERE k = 'ws_id');
  $$,
  '23514',
  NULL,
  'L2 constraint trigger tutarsız owner_id / owner üyeliğini reddeder'
);

-- Yeni owner Ayşe haneyi kapatır -> cascade ile tüm bağlı veriler temizlenir, L2 engellemez
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'a2222222-2222-2222-2222-222222222222', true);
SELECT set_config('request.jwt.claims', '{"sub":"a2222222-2222-2222-2222-222222222222","role":"authenticated"}', true);

SELECT lives_ok(
  $$ SELECT public.close_household((SELECT v::uuid FROM _t5 WHERE k = 'ws_id')) $$,
  'Owner close_household ile haneyi kapatabilir (cascade sorunsuz)'
);

RESET ROLE;
SELECT is(
  (SELECT count(*) FROM public.workspaces WHERE id = (SELECT v::uuid FROM _t5 WHERE k = 'ws_id'))
  + (SELECT count(*) FROM public.workspace_members WHERE workspace_id = (SELECT v::uuid FROM _t5 WHERE k = 'ws_id'))
  + (SELECT count(*) FROM public.household_join_codes WHERE workspace_id = (SELECT v::uuid FROM _t5 WHERE k = 'ws_id'))
  + (SELECT count(*) FROM public.recurring_payments WHERE workspace_id = (SELECT v::uuid FROM _t5 WHERE k = 'ws_id')),
  0::bigint,
  'close_household sonrası hane, üyeler, kodlar ve ödemeler tamamen silinir'
);

SELECT * FROM finish();
ROLLBACK;
