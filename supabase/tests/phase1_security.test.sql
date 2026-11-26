-- =============================================================================
-- Faz 1 Güvenlik Temeli pgTAP Testleri (Denetim M1, M2, M3, M4, L1, L4 dahil)
-- =============================================================================
BEGIN;

CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;

SELECT plan(69);

-- -----------------------------------------------------------------------------
-- 1. Şema, 8/8 RLS, İndeksler (L4) ve Kolon/Tablo İzinleri (M1)
-- -----------------------------------------------------------------------------
SELECT has_schema('private', 'private şeması mevcut');

SELECT ok(
  (SELECT count(*) = 8 AND bool_and(c.relrowsecurity)
     FROM pg_class c
     JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname IN (
        'profiles', 'workspaces', 'workspace_members',
        'household_join_codes', 'join_code_attempts',
        'recurring_payments', 'payment_history', 'notifications'
      )),
  '8 public tablonun 8/8 tamamında RLS aktif'
);

SELECT ok(
  NOT EXISTS (
    SELECT 1
      FROM information_schema.role_table_grants
     WHERE grantee = 'anon'
       AND table_schema = 'public'
       AND table_name IN (
         'profiles', 'workspaces', 'workspace_members',
         'household_join_codes', 'join_code_attempts',
         'recurring_payments', 'payment_history', 'notifications'
       )
  ),
  'anon rolünün hiçbir public tabloda izni yok'
);

-- L4: Gerekli FK indeksleri mevcut
SELECT has_index('public', 'workspaces',           'ws_owner_idx',       'workspaces(owner_id) indeksi mevcut');
SELECT has_index('public', 'household_join_codes', 'hjc_ws_idx',         'household_join_codes(workspace_id) indeksi mevcut');
SELECT has_index('public', 'notifications',        'notif_payment_idx',  'notifications(payment_id) indeksi mevcut');
SELECT has_index('public', 'notifications',        'notif_user_ws_idx',  'notifications(user_id, workspace_id) indeksi mevcut');

-- M1: Kolon bazlı kritik izin kısıtları
SELECT ok(NOT has_column_privilege('authenticated', 'public.workspaces', 'owner_id', 'UPDATE'),
          'authenticated -> workspaces.owner_id UPDATE izni yok');
SELECT ok(NOT has_column_privilege('authenticated', 'public.workspaces', 'type', 'UPDATE'),
          'authenticated -> workspaces.type UPDATE izni yok');
SELECT ok(NOT has_column_privilege('authenticated', 'public.recurring_payments', 'created_by', 'INSERT'),
          'authenticated -> recurring_payments.created_by INSERT izni yok');
SELECT ok(NOT has_column_privilege('authenticated', 'public.recurring_payments', 'workspace_id', 'UPDATE'),
          'authenticated -> recurring_payments.workspace_id UPDATE izni yok');

-- -----------------------------------------------------------------------------
-- 2. Private Fonksiyon EXECUTE İzinleri (§8.3)
-- -----------------------------------------------------------------------------
SELECT ok(has_function_privilege('authenticated', 'private.is_member(uuid)', 'EXECUTE'),
          'authenticated -> private.is_member EXECUTE var');
SELECT ok(has_function_privilege('authenticated', 'private.has_role(uuid, text[])', 'EXECUTE'),
          'authenticated -> private.has_role EXECUTE var');
SELECT ok(has_function_privilege('authenticated', 'private.shares_workspace(uuid)', 'EXECUTE'),
          'authenticated -> private.shares_workspace EXECUTE var');

SELECT ok(NOT has_function_privilege('anon', 'private.is_member(uuid)', 'EXECUTE'),
          'anon -> private.is_member EXECUTE yok');
SELECT ok(NOT has_function_privilege('authenticated', 'private.generate_join_code()', 'EXECUTE'),
          'authenticated -> private.generate_join_code EXECUTE yok');
SELECT ok(NOT has_function_privilege('authenticated', 'private.is_notification_recipient(uuid, uuid)', 'EXECUTE'),
          'authenticated -> private.is_notification_recipient EXECUTE yok');
SELECT ok(NOT has_function_privilege('anon', 'private.is_notification_recipient(uuid, uuid)', 'EXECUTE'),
          'anon -> private.is_notification_recipient EXECUTE yok');

SELECT matches(
  private.generate_join_code(),
  '^[A-HJKMNP-Z2-9]{12}$',
  'generate_join_code 12 karakterlik güvenli alfabede kod üretir'
);

-- -----------------------------------------------------------------------------
-- 3. Anon Rolüyle Canlı Erişim Denemeleri (M4)
-- -----------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT throws_ok($$ SELECT 1 FROM public.profiles $$,             '42501', NULL, 'anon profiles okuyamaz');
SELECT throws_ok($$ SELECT 1 FROM public.workspaces $$,           '42501', NULL, 'anon workspaces okuyamaz');
SELECT throws_ok($$ SELECT 1 FROM public.recurring_payments $$,   '42501', NULL, 'anon recurring_payments okuyamaz');
SELECT throws_ok($$ SELECT 1 FROM public.household_join_codes $$, '42501', NULL, 'anon household_join_codes okuyamaz');
SELECT throws_ok($$ SELECT 1 FROM public.notifications $$,        '42501', NULL, 'anon notifications okuyamaz');
RESET ROLE;

-- -----------------------------------------------------------------------------
-- 4. Fixture: 5 Kullanıcı + 2 Farklı Hane (Hane A ve Hane B) + Kişisel Ödemeler
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_ali      uuid := '11111111-1111-1111-1111-111111111111';
  v_ayse     uuid := '22222222-2222-2222-2222-222222222222';
  v_mehmet   uuid := '33333333-3333-3333-3333-333333333333';
  v_yabanci  uuid := '44444444-4444-4444-4444-444444444444';
  v_tek      uuid := '55555555-5555-5555-5555-555555555555';
  v_hane_a   uuid := 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
  v_hane_b   uuid := 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb';
  v_ali_ws   uuid;
  v_ayse_ws  uuid;
  v_p_ali    uuid := '10000000-0000-0000-0000-000000000001';
  v_p_ayse   uuid := '10000000-0000-0000-0000-000000000002';
  v_p_hane_b uuid := '10000000-0000-0000-0000-000000000003';
BEGIN
  INSERT INTO auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
  VALUES
    (v_ali,     '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ali@test.local',     '{"full_name":"Ali","avatar_url":"javascript:alert(1)"}', now(), now()),
    (v_ayse,    '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ayse@test.local',    '{"full_name":"Ayşe","avatar_url":"https://example.com/a.png"}', now(), now()),
    (v_mehmet,  '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'mehmet@test.local',  '{"full_name":"Mehmet"}',  now(), now()),
    (v_yabanci, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'yabanci@test.local', '{"full_name":"Yabancı"}', now(), now()),
    (v_tek,     '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tek@test.local',     '{"full_name":"Tek"}',     now(), now());

  -- Hane A (Ali owner, Ayşe admin, Mehmet member)
  INSERT INTO public.workspaces (id, name, type, owner_id)
  VALUES (v_hane_a, 'Hane A', 'household', v_ali);

  INSERT INTO public.workspace_members (workspace_id, user_id, role)
  VALUES
    (v_hane_a, v_ali,    'owner'),
    (v_hane_a, v_ayse,   'admin'),
    (v_hane_a, v_mehmet, 'member');

  INSERT INTO public.household_join_codes (workspace_id, code, created_by)
  VALUES (v_hane_a, 'ABCDEFGH2345', v_ali);

  -- Hane B (Yabancı owner)
  INSERT INTO public.workspaces (id, name, type, owner_id)
  VALUES (v_hane_b, 'Hane B', 'household', v_yabanci);

  INSERT INTO public.workspace_members (workspace_id, user_id, role)
  VALUES (v_hane_b, v_yabanci, 'owner');

  -- Kişisel ödemeler + geçmiş + bildirimler
  SELECT id INTO v_ali_ws  FROM public.workspaces WHERE owner_id = v_ali  AND type = 'personal';
  SELECT id INTO v_ayse_ws FROM public.workspaces WHERE owner_id = v_ayse AND type = 'personal';

  INSERT INTO public.recurring_payments (id, workspace_id, created_by, name, category, amount, frequency, next_due_date)
  VALUES
    (v_p_ali,    v_ali_ws,  v_ali,     'Ali Netflix', 'streaming', 250.00, 'monthly', CURRENT_DATE + 2),
    (v_p_ayse,   v_ayse_ws, v_ayse,    'Ayşe Spor',   'health',    900.00, 'monthly', CURRENT_DATE + 2),
    (v_p_hane_b, v_hane_b,  v_yabanci, 'Hane B Kira', 'rent',     15000.00, 'monthly', CURRENT_DATE + 2);

  INSERT INTO public.payment_history (payment_id, recorded_by, amount, due_date, status)
  VALUES
    (v_p_ali,    v_ali,     250.00,   CURRENT_DATE - 30, 'paid'),
    (v_p_hane_b, v_yabanci, 15000.00, CURRENT_DATE - 30, 'paid');

  INSERT INTO public.notifications (user_id, workspace_id, payment_id, kind, due_date)
  VALUES
    (v_ali,     v_ali_ws, v_p_ali,    'payment_due', CURRENT_DATE + 2),
    (v_yabanci, v_hane_b, v_p_hane_b, 'payment_due', CURRENT_DATE + 2);
END $$;

-- Otomatik kişisel workspace + L1 avatar_url sanitize doğrulaması
SELECT is(
  (SELECT avatar_url FROM public.profiles WHERE id = '11111111-1111-1111-1111-111111111111'),
  NULL::text,
  'handle_new_user geçersiz javascript: avatar_url değerini NULL yapar'
);
SELECT is(
  (SELECT avatar_url FROM public.profiles WHERE id = '22222222-2222-2222-2222-222222222222'),
  'https://example.com/a.png',
  'handle_new_user geçerli https:// avatar_url değerini korur'
);
SELECT is(
  (SELECT count(*) FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal'),
  1::bigint,
  'handle_new_user kişisel workspace oluşturdu'
);

-- -----------------------------------------------------------------------------
-- 5. Kişisel Workspace ve Kod Kısıtları (Trigger & Unique Index)
-- -----------------------------------------------------------------------------
SELECT throws_ok(
  $$ INSERT INTO public.workspaces (name, type, owner_id)
     VALUES ('İkinci Kişisel', 'personal', '11111111-1111-1111-1111-111111111111') $$,
  '23505', NULL, 'İkinci kişisel workspace partial unique index tarafından engellenir'
);
SELECT throws_ok(
  $$ DELETE FROM public.workspaces
      WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal' $$,
  '42501', NULL, 'Kişisel workspace silinemez (trigger koruması)'
);
SELECT throws_ok(
  $$ UPDATE public.workspaces SET type = 'household'
      WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal' $$,
  '42501', NULL, 'Kişisel workspace tipi değiştirilemez'
);
SELECT throws_ok(
  $$ INSERT INTO public.workspace_members (workspace_id, user_id, role)
     SELECT id, '22222222-2222-2222-2222-222222222222', 'member'
       FROM public.workspaces
      WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal' $$,
  '42501', NULL, 'Kişisel workspace''e ikinci üye eklenemez'
);
SELECT throws_ok(
  $$ INSERT INTO public.household_join_codes (workspace_id, code, created_by)
     SELECT id, 'ZZZZYYYY2345', '11111111-1111-1111-1111-111111111111'
       FROM public.workspaces
      WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal' $$,
  '42501', NULL, 'Kişisel workspace''e katılım kodu bağlanamaz'
);
SELECT throws_ok(
  $$ INSERT INTO public.household_join_codes (workspace_id, code, created_by)
     VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'HJKMNPQR2345', '11111111-1111-1111-1111-111111111111') $$,
  '23505', NULL, 'Aynı haneye ikinci aktif katılım kodu eklenemez'
);

-- -----------------------------------------------------------------------------
-- 6. Authenticated İzolasyon, Yetkisiz Yazma Reddi ve Rol Matrisi (M1, M4, L1)
-- -----------------------------------------------------------------------------
-- Ali (owner - Hane A)
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
SELECT set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

-- L1: avatar_url CHECK kısıtı
SELECT throws_ok(
  $$ UPDATE public.profiles SET avatar_url = 'javascript:alert(1)' WHERE id = '11111111-1111-1111-1111-111111111111' $$,
  '23514', NULL, 'avatar_url https:// olmadan güncellenemez'
);
SELECT lives_ok(
  $$ UPDATE public.profiles SET avatar_url = 'https://cdn.example.com/ali.png' WHERE id = '11111111-1111-1111-1111-111111111111' $$,
  'avatar_url geçerli https:// ile güncellenebilir'
);

-- İki farklı kişisel workspace + iki farklı hane izolasyonu + history + notifications
SELECT is((SELECT count(*) FROM public.recurring_payments WHERE id = '10000000-0000-0000-0000-000000000002'), 0::bigint,
          'Kişisel izolasyon: Ali, Ayşe''nin kişisel ödemesini göremez');
SELECT is((SELECT count(*) FROM public.recurring_payments WHERE workspace_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'), 0::bigint,
          'Hane izolasyonu: Ali, Hane B ödemelerini göremez');
SELECT is((SELECT count(*) FROM public.payment_history WHERE payment_id = '10000000-0000-0000-0000-000000000003'), 0::bigint,
          'payment_history izolasyonu: Ali, Hane B geçmişini göremez');
SELECT is((SELECT count(*) FROM public.notifications WHERE workspace_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'), 0::bigint,
          'notifications izolasyonu: Ali, Hane B bildirimlerini göremez');

-- Authenticated yetkisiz tablolara doğrudan yazma reddi (kolon/tablo GRANT koruması)
SELECT throws_ok($$ INSERT INTO public.workspaces (name, type, owner_id) VALUES ('X', 'household', '11111111-1111-1111-1111-111111111111') $$,
                 '42501', NULL, 'authenticated workspaces tablosuna doğrudan INSERT yapamaz');
SELECT throws_ok($$ UPDATE public.workspaces SET owner_id = '22222222-2222-2222-2222-222222222222' WHERE id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' $$,
                 '42501', NULL, 'authenticated workspaces.owner_id güncelleyemez');
SELECT throws_ok($$ INSERT INTO public.workspace_members (workspace_id, user_id, role) VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444', 'member') $$,
                 '42501', NULL, 'authenticated workspace_members tablosuna doğrudan INSERT yapamaz');
SELECT throws_ok($$ INSERT INTO public.household_join_codes (workspace_id, code) VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'PPPPQQQQ2345') $$,
                 '42501', NULL, 'authenticated household_join_codes tablosuna doğrudan INSERT yapamaz');
SELECT throws_ok($$ INSERT INTO public.payment_history (payment_id, amount, due_date, status) VALUES ('10000000-0000-0000-0000-000000000001', 10, CURRENT_DATE, 'paid') $$,
                 '42501', NULL, 'authenticated payment_history tablosuna doğrudan INSERT yapamaz');
SELECT throws_ok($$ INSERT INTO public.notifications (user_id, workspace_id, payment_id, kind, due_date) VALUES ('11111111-1111-1111-1111-111111111111', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '10000000-0000-0000-0000-000000000001', 'payment_due', CURRENT_DATE) $$,
                 '42501', NULL, 'authenticated notifications tablosuna doğrudan INSERT yapamaz');

-- Owner Hane A üyelerini ve kodunu görür; iki ödeme ekler (biri Mehmet'e atanmış, biri NULL)
SELECT is((SELECT count(*) FROM public.workspace_members WHERE workspace_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'), 3::bigint,
          'RLS recursion yok: Ali Hane A üyelerini okuyabilir');
SELECT is((SELECT count(*) FROM public.household_join_codes WHERE workspace_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'), 1::bigint,
          'Owner aktif hane kodunu görebilir');

SELECT lives_ok(
  $$ INSERT INTO public.recurring_payments
       (workspace_id, assigned_to, name, category, amount, frequency, next_due_date)
     VALUES
       ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333',
        'Elektrik', 'utilities', 850.50, 'monthly', CURRENT_DATE + 5),
       ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', NULL,
        'Apartman Aidatı', 'utilities', 600.00, 'monthly', CURRENT_DATE + 4) $$,
  'Owner haneye atanmış ve atamasız (NULL) ödemeler ekleyebilir'
);

-- Başka hanenin üyesine (Yabancı) atama reddedilir (composite FK)
SELECT throws_ok(
  $$ INSERT INTO public.recurring_payments
       (workspace_id, assigned_to, name, category, amount, frequency, next_due_date)
     VALUES
       ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444',
        'Su', 'utilities', 300.00, 'monthly', CURRENT_DATE + 5) $$,
  '23503', NULL, 'Başka hanenin üyesine assigned_to atanamaz (composite FK)'
);

-- workspace_id ve created_by güncelleme reddedilir
SELECT throws_ok(
  $$ UPDATE public.recurring_payments
        SET workspace_id = (SELECT id FROM public.workspaces WHERE owner_id = '11111111-1111-1111-1111-111111111111' AND type = 'personal')
      WHERE name = 'Elektrik' $$,
  '42501', NULL, 'Ödemenin workspace_id alanı güncellenemez'
);
SELECT throws_ok(
  $$ UPDATE public.recurring_payments
        SET created_by = '22222222-2222-2222-2222-222222222222'
      WHERE name = 'Elektrik' $$,
  '42501', NULL, 'Ödemenin created_by alanı güncellenemez'
);

-- Ayşe (admin - Hane A)
SELECT set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
SELECT set_config('request.jwt.claims', '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}', true);

SELECT is((SELECT count(*) FROM public.household_join_codes WHERE workspace_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'), 0::bigint,
          'Admin hane kodunu göremez (owner-only RLS)');
SELECT is((SELECT count(*) FROM public.recurring_payments WHERE id = '10000000-0000-0000-0000-000000000001'), 0::bigint,
          'Kişisel izolasyon: Ayşe, Ali''nin kişisel ödemesini göremez');
SELECT is((SELECT count(*) FROM public.payment_history WHERE payment_id = '10000000-0000-0000-0000-000000000001'), 0::bigint,
          'payment_history izolasyonu: Ayşe, Ali''nin kişisel geçmişini göremez');

-- Admin başkasının (Ali) oluşturduğu Hane A ödemesini düzenleyebilir
UPDATE public.recurring_payments SET amount = 920.00 WHERE name = 'Elektrik';
SELECT is((SELECT amount FROM public.recurring_payments WHERE name = 'Elektrik'), 920.00::numeric(12, 2),
          'Admin başka üyenin hane ödemesini düzenleyebilir');

-- Mehmet (member - Hane A)
SELECT set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
SELECT set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);

SELECT is((SELECT count(*) FROM public.household_join_codes WHERE workspace_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'), 0::bigint,
          'Member hane kodunu göremez (owner-only RLS)');

SELECT lives_ok(
  $$ INSERT INTO public.recurring_payments
       (workspace_id, name, category, amount, frequency, next_due_date)
     VALUES
       ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'İnternet', 'utilities', 450.00, 'monthly', CURRENT_DATE + 3) $$,
  'Member kendi hanesine ödeme ekleyebilir'
);

-- Member başkasının (Ali) ödemesini düzenleyemez ve silemez
UPDATE public.recurring_payments SET amount = 1.00 WHERE name = 'Elektrik';
SELECT is((SELECT amount FROM public.recurring_payments WHERE name = 'Elektrik'), 920.00::numeric(12, 2),
          'Sıradan member başkasının ödemesini düzenleyemez');

DELETE FROM public.recurring_payments WHERE name = 'Elektrik';
SELECT is((SELECT count(*) FROM public.recurring_payments WHERE name = 'Elektrik'), 1::bigint,
          'Sıradan member başkasının ödemesini silemez');

-- Yabancı (üye değil - Hane B owner)
SELECT set_config('request.jwt.claim.sub', '44444444-4444-4444-4444-444444444444', true);
SELECT set_config('request.jwt.claims', '{"sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}', true);

SELECT is((SELECT count(*) FROM public.recurring_payments WHERE workspace_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'), 0::bigint,
          'Hane izolasyonu: Yabancı Hane A ödemelerini göremez');
SELECT throws_ok(
  $$ INSERT INTO public.recurring_payments
       (workspace_id, name, category, amount, frequency, next_due_date)
     VALUES
       ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'İzinsiz', 'other', 10.00, 'monthly', CURRENT_DATE + 1) $$,
  '42501', NULL, 'Üye olmayan kullanıcı başka haneye ödeme ekleyemez'
);

RESET ROLE;

-- -----------------------------------------------------------------------------
-- 7. M2: Üyelik Silinince Bildirim Temizliği (assigned_to belirli VE NULL)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_mehmet  uuid := '33333333-3333-3333-3333-333333333333';
  v_ayse    uuid := '22222222-2222-2222-2222-222222222222';
  v_hane_a  uuid := 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
  v_p_el    uuid;
  v_p_aidat uuid;
BEGIN
  SELECT id INTO v_p_el    FROM public.recurring_payments WHERE name = 'Elektrik';
  SELECT id INTO v_p_aidat FROM public.recurring_payments WHERE name = 'Apartman Aidatı';

  -- Mehmet hem atanmış (Elektrik) hem atamasız (Aidat) ödemeden bildirim alır
  INSERT INTO public.notifications (user_id, workspace_id, payment_id, kind, due_date)
  VALUES
    (v_mehmet, v_hane_a, v_p_el,    'payment_due', CURRENT_DATE + 5),
    (v_mehmet, v_hane_a, v_p_aidat, 'payment_due', CURRENT_DATE + 4),
    (v_ayse,   v_hane_a, v_p_aidat, 'payment_due', CURRENT_DATE + 4);
END $$;

-- Mehmet haneden ayrılınca her iki bildirimi de DB trigger'ı ile silinir; Ayşe'ninki kalır
DELETE FROM public.workspace_members
 WHERE workspace_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
   AND user_id = '33333333-3333-3333-3333-333333333333';

SELECT is(
  (SELECT assigned_to FROM public.recurring_payments WHERE name = 'Elektrik'),
  NULL::uuid,
  'Üye ayrılınca assigned_to NULL olur, ödeme hanede kalır'
);
SELECT is(
  (SELECT count(*) FROM public.notifications
    WHERE user_id = '33333333-3333-3333-3333-333333333333'
      AND workspace_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  0::bigint,
  'M2: Üye ayrılınca hem assigned_to belirli hem NULL ödemelerin bildirimleri silinir'
);
SELECT is(
  (SELECT count(*) FROM public.notifications
    WHERE user_id = '22222222-2222-2222-2222-222222222222'
      AND workspace_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  1::bigint,
  'M2: Başka üyenin (Ayşe) bildirimi etkilenmez'
);

-- Ek RLS doğrulaması: bir şekilde eski bildirim satırı kalsa bile eski üye (Mehmet) okuyamaz
INSERT INTO public.notifications (user_id, workspace_id, payment_id, kind, due_date)
SELECT '33333333-3333-3333-3333-333333333333', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', id, 'payment_due', CURRENT_DATE + 4
  FROM public.recurring_payments WHERE name = 'Apartman Aidatı';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);
SELECT set_config('request.jwt.claims', '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}', true);

SELECT is(
  (SELECT count(*) FROM public.notifications WHERE workspace_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
  0::bigint,
  'M2 RLS: Haneden ayrılan üye n_sel politikası gereği eski hane bildirimlerini okuyamaz'
);
RESET ROLE;

-- -----------------------------------------------------------------------------
-- 8. M3: Hesap Silme Cascade (Normal Sıra + Tersine Çevrilmiş FK Sırası!)
-- -----------------------------------------------------------------------------
-- Başka üyesi olan hanenin owner'ı (Ali) hesabını silemez
SELECT throws_ok(
  $$ DELETE FROM auth.users WHERE id = '11111111-1111-1111-1111-111111111111' $$,
  '42501', NULL, 'Başka üyesi olan hanenin owner''ı hesabını silemez'
);

-- Hanede ödeme oluşturmuş eski üye Mehmet hesabını silebilir; created_by NULL olur
SELECT lives_ok(
  $$ DELETE FROM auth.users WHERE id = '33333333-3333-3333-3333-333333333333' $$,
  'Sıradan kullanıcının hesabı silinince created_by SET NULL trigger''a takılmaz'
);

-- M3 Kanıtı: workspaces_owner_id_fkey'i DROP/ADD ederek FK cascade sırasını tersine çevir
-- (workspace_members cascade'i workspaces'tan ÖNCE tetiklenecek)
ALTER TABLE public.workspaces DROP CONSTRAINT workspaces_owner_id_fkey;
ALTER TABLE public.workspaces ADD CONSTRAINT workspaces_owner_id_fkey
  FOREIGN KEY (owner_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

SELECT lives_ok(
  $$ DELETE FROM auth.users WHERE id = '55555555-5555-5555-5555-555555555555' $$,
  'M3: Tersine çevrilmiş FK cascade sırasında bile hesap silme hatasız çalışır'
);

-- Profil silinmeden doğrudan kişisel workspace üyeliği silinemez
SELECT throws_ok(
  $$ DELETE FROM public.workspace_members
      WHERE user_id = '22222222-2222-2222-2222-222222222222'
        AND workspace_id = (SELECT id FROM public.workspaces WHERE owner_id = '22222222-2222-2222-2222-222222222222' AND type = 'personal') $$,
  '42501', NULL, 'M3: Profil dururken kişisel workspace üyeliği silinemez'
);

SELECT * FROM finish();

ROLLBACK;
