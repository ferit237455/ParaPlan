-- =============================================================================
-- Faz 5A / Migration 8: Hane RPC Sertleştirme (Eşzamanlılık, TOCTOU ve 10 Hane Sınırı)
-- İleriye dönük düzeltme migration'ı (uygulanmış geçmiş değiştirilmez).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. join_household_by_code: FOR UPDATE sonrası varlık + aktif kod tekrar doğrulaması
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.join_household_by_code(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid           uuid := (SELECT auth.uid());
  v_now           timestamptz := pg_catalog.now();
  v_fail_15m      bigint;
  v_fail_24h      bigint;
  v_norm          text;
  v_ws_id         uuid;
  v_ws_name       text;
  v_member_count  bigint;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  -- Aynı kullanıcının paralel kod denemelerini sıraya al (kilit sırası 1: advisory lock)
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('join_code:' || v_uid::text, 0)
  );

  SELECT
    pg_catalog.count(*) FILTER (WHERE a.attempted_at >= v_now - INTERVAL '15 minutes'),
    pg_catalog.count(*)
    INTO v_fail_15m, v_fail_24h
    FROM public.join_code_attempts a
   WHERE a.user_id = v_uid
     AND a.success = false
     AND a.attempted_at >= v_now - INTERVAL '24 hours';

  IF v_fail_15m >= 5 OR v_fail_24h >= 20 THEN
    RETURN pg_catalog.jsonb_build_object('status', 'rate_limited');
  END IF;

  v_norm := pg_catalog.regexp_replace(
    pg_catalog.upper(COALESCE(p_code, '')),
    '[\s-]+',
    '',
    'g'
  );

  IF v_norm !~ '^[A-HJKMNP-Z2-9]{12}$' THEN
    INSERT INTO public.join_code_attempts (user_id, success) VALUES (v_uid, false);
    RETURN pg_catalog.jsonb_build_object('status', 'invalid_code');
  END IF;

  SELECT c.workspace_id, w.name
    INTO v_ws_id, v_ws_name
    FROM public.household_join_codes c
    JOIN public.workspaces w
      ON w.id = c.workspace_id
   WHERE c.code = v_norm
     AND c.is_active = true
     AND w.type = 'household';

  IF NOT FOUND THEN
    INSERT INTO public.join_code_attempts (user_id, success) VALUES (v_uid, false);
    RETURN pg_catalog.jsonb_build_object('status', 'invalid_code');
  END IF;

  -- Hedef haneyi kilitle (kilit sırası 2: workspace satır kilidi)
  PERFORM 1
     FROM public.workspaces w
    WHERE w.id = v_ws_id
      AND w.type = 'household'
      FOR UPDATE;

  -- Eşzamanlı close_household ile hane silindiyse FK hatası yerine invalid_code dön
  IF NOT FOUND THEN
    INSERT INTO public.join_code_attempts (user_id, success) VALUES (v_uid, false);
    RETURN pg_catalog.jsonb_build_object('status', 'invalid_code');
  END IF;

  -- Kilit sonrası kodun hâlâ aktif ve aynı haneye ait olduğunu tekrar doğrula (TOCTOU)
  IF NOT EXISTS (
    SELECT 1
      FROM public.household_join_codes c
     WHERE c.workspace_id = v_ws_id
       AND c.code = v_norm
       AND c.is_active = true
  ) THEN
    INSERT INTO public.join_code_attempts (user_id, success) VALUES (v_uid, false);
    RETURN pg_catalog.jsonb_build_object('status', 'invalid_code');
  END IF;

  IF EXISTS (
    SELECT 1
      FROM public.workspace_members wm
     WHERE wm.workspace_id = v_ws_id
       AND wm.user_id = v_uid
  ) THEN
    RETURN pg_catalog.jsonb_build_object(
      'status',         'already_member',
      'workspace_id',   v_ws_id,
      'workspace_name', v_ws_name
    );
  END IF;

  SELECT pg_catalog.count(*)
    INTO v_member_count
    FROM public.workspace_members wm
   WHERE wm.workspace_id = v_ws_id;

  IF v_member_count >= 20 THEN
    RETURN pg_catalog.jsonb_build_object('status', 'household_full');
  END IF;

  INSERT INTO public.workspace_members (workspace_id, user_id, role)
  VALUES (v_ws_id, v_uid, 'member');

  INSERT INTO public.join_code_attempts (user_id, success)
  VALUES (v_uid, true);

  RETURN pg_catalog.jsonb_build_object(
    'status',         'joined',
    'workspace_id',   v_ws_id,
    'workspace_name', v_ws_name
  );
END;
$$;

REVOKE ALL ON FUNCTION public.join_household_by_code(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.join_household_by_code(text) TO authenticated;

-- -----------------------------------------------------------------------------
-- 2. regenerate_join_code: FOR UPDATE sonrası owner rolü tekrar doğrulaması
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.regenerate_join_code(p_workspace_id uuid)
RETURNS text
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid     uuid := (SELECT auth.uid());
  v_code    text;
  v_attempt integer := 0;
BEGIN
  IF v_uid IS NULL OR NOT private.has_role(p_workspace_id, ARRAY['owner']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
     FROM public.workspaces w
    WHERE w.id = p_workspace_id
      AND w.type = 'household'
      FOR UPDATE;

  IF NOT FOUND OR NOT private.has_role(p_workspace_id, ARRAY['owner']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.household_join_codes c
     SET is_active      = false,
         deactivated_at = pg_catalog.now()
   WHERE c.workspace_id = p_workspace_id
     AND c.is_active = true;

  LOOP
    v_attempt := v_attempt + 1;
    v_code := private.generate_join_code();
    BEGIN
      INSERT INTO public.household_join_codes (workspace_id, code, is_active, created_by)
      VALUES (p_workspace_id, v_code, true, v_uid);
      EXIT;
    EXCEPTION WHEN unique_violation THEN
      IF v_attempt >= 5 THEN
        RAISE EXCEPTION 'Katılım kodu üretilemedi. Lütfen tekrar deneyin.' USING ERRCODE = 'P0001';
      END IF;
    END;
  END LOOP;

  RETURN v_code;
END;
$$;

REVOKE ALL ON FUNCTION public.regenerate_join_code(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.regenerate_join_code(uuid) TO authenticated;

-- -----------------------------------------------------------------------------
-- 3. disable_join_code: FOR UPDATE sonrası owner rolü tekrar doğrulaması
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.disable_join_code(p_workspace_id uuid)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
BEGIN
  IF v_uid IS NULL OR NOT private.has_role(p_workspace_id, ARRAY['owner']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
     FROM public.workspaces w
    WHERE w.id = p_workspace_id
      AND w.type = 'household'
      FOR UPDATE;

  IF NOT FOUND OR NOT private.has_role(p_workspace_id, ARRAY['owner']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.household_join_codes c
     SET is_active      = false,
         deactivated_at = pg_catalog.now()
   WHERE c.workspace_id = p_workspace_id
     AND c.is_active = true;
END;
$$;

REVOKE ALL ON FUNCTION public.disable_join_code(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.disable_join_code(uuid) TO authenticated;

-- -----------------------------------------------------------------------------
-- 4. leave_household: workspaces FOR UPDATE kilidiyle güvenli sıralama
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.leave_household(p_workspace_id uuid)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid  uuid := (SELECT auth.uid());
  v_role text;
BEGIN
  IF v_uid IS NULL OR NOT private.is_member(p_workspace_id) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
     FROM public.workspaces w
    WHERE w.id = p_workspace_id
      AND w.type = 'household'
      FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  SELECT wm.role
    INTO v_role
    FROM public.workspace_members wm
   WHERE wm.workspace_id = p_workspace_id
     AND wm.user_id = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  IF v_role = 'owner' THEN
    RAISE EXCEPTION 'Hane sahibi ayrılmadan önce sahipliği devretmeli veya haneyi kapatmalıdır.'
      USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.workspace_members wm
   WHERE wm.workspace_id = p_workspace_id
     AND wm.user_id = v_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.leave_household(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.leave_household(uuid) TO authenticated;

-- -----------------------------------------------------------------------------
-- 5. remove_member: workspaces FOR UPDATE kilidiyle güvenli sıralama
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.remove_member(
  p_workspace_id   uuid,
  p_target_user_id uuid
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid         uuid := (SELECT auth.uid());
  v_caller_role text;
  v_target_role text;
BEGIN
  IF v_uid IS NULL OR NOT private.has_role(p_workspace_id, ARRAY['owner', 'admin']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
     FROM public.workspaces w
    WHERE w.id = p_workspace_id
      AND w.type = 'household'
      FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  SELECT wm.role
    INTO v_caller_role
    FROM public.workspace_members wm
   WHERE wm.workspace_id = p_workspace_id
     AND wm.user_id = v_uid;

  IF NOT FOUND OR v_caller_role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  IF p_target_user_id IS NULL OR p_target_user_id = v_uid THEN
    RAISE EXCEPTION 'Kendinizi çıkaramazsınız; haneden ayrılma işlemini kullanın.'
      USING ERRCODE = '22023';
  END IF;

  SELECT wm.role
    INTO v_target_role
    FROM public.workspace_members wm
   WHERE wm.workspace_id = p_workspace_id
     AND wm.user_id = p_target_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Üye bulunamadı.' USING ERRCODE = 'P0002';
  END IF;

  IF v_target_role = 'owner' THEN
    RAISE EXCEPTION 'Hane sahibi çıkarılamaz.' USING ERRCODE = '42501';
  END IF;

  IF v_caller_role = 'admin' AND v_target_role <> 'member' THEN
    RAISE EXCEPTION 'Yönetici yalnızca üye rolündeki kişileri çıkarabilir.'
      USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.workspace_members wm
   WHERE wm.workspace_id = p_workspace_id
     AND wm.user_id = p_target_user_id;
END;
$$;

REVOKE ALL ON FUNCTION public.remove_member(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.remove_member(uuid, uuid) TO authenticated;

-- -----------------------------------------------------------------------------
-- 6. set_member_role: workspaces FOR UPDATE kilidi + owner tekrar doğrulaması
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_member_role(
  p_workspace_id   uuid,
  p_target_user_id uuid,
  p_role           text
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid         uuid := (SELECT auth.uid());
  v_target_role text;
BEGIN
  IF v_uid IS NULL OR NOT private.has_role(p_workspace_id, ARRAY['owner']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
     FROM public.workspaces w
    WHERE w.id = p_workspace_id
      AND w.type = 'household'
      FOR UPDATE;

  IF NOT FOUND OR NOT private.has_role(p_workspace_id, ARRAY['owner']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  IF p_role IS NULL OR p_role NOT IN ('admin', 'member') THEN
    RAISE EXCEPTION 'Geçersiz rol. Yalnızca admin veya member atanabilir.'
      USING ERRCODE = '22023';
  END IF;

  IF p_target_user_id IS NULL OR p_target_user_id = v_uid THEN
    RAISE EXCEPTION 'Kendi rolünüzü doğrudan değiştiremezsiniz.'
      USING ERRCODE = '22023';
  END IF;

  SELECT wm.role
    INTO v_target_role
    FROM public.workspace_members wm
   WHERE wm.workspace_id = p_workspace_id
     AND wm.user_id = p_target_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Üye bulunamadı.' USING ERRCODE = 'P0002';
  END IF;

  IF v_target_role = 'owner' THEN
    RAISE EXCEPTION 'Hane sahibinin rolü değiştirilemez.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.workspace_members wm
     SET role = p_role
   WHERE wm.workspace_id = p_workspace_id
     AND wm.user_id = p_target_user_id;
END;
$$;

REVOKE ALL ON FUNCTION public.set_member_role(uuid, uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_member_role(uuid, uuid, text) TO authenticated;

-- -----------------------------------------------------------------------------
-- 7. transfer_ownership:
--    - Önce hedef kullanıcı için 'create_household:<uid>' advisory lock (kilit sırası 1)
--    - Sonra workspace FOR UPDATE satır kilidi (kilit sırası 2)
--    - Kilit sonrası owner rolü tekrar doğrulaması
--    - Hedef kullanıcı için 10 hane sahipliği sınırı kontrolü
--    - L2 constraint trigger DEFERRABLE -> IMMEDIATE
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.transfer_ownership(
  p_workspace_id uuid,
  p_new_owner_id uuid
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid                uuid := (SELECT auth.uid());
  v_target_owned_count bigint;
BEGIN
  IF v_uid IS NULL OR NOT private.has_role(p_workspace_id, ARRAY['owner']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  IF p_new_owner_id IS NULL OR p_new_owner_id = v_uid THEN
    RAISE EXCEPTION 'Geçerli bir hedef üye seçmelisiniz.' USING ERRCODE = '22023';
  END IF;

  -- Kilit sırası 1: Hedef kullanıcının hane sahipliği kilidi (create_household ile aynı anahtar)
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('create_household:' || p_new_owner_id::text, 0)
  );

  -- Kilit sırası 2: Hedef workspace satır kilidi
  PERFORM 1
     FROM public.workspaces w
    WHERE w.id = p_workspace_id
      AND w.type = 'household'
      FOR UPDATE;

  IF NOT FOUND OR NOT private.has_role(p_workspace_id, ARRAY['owner']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM public.workspace_members wm
     WHERE wm.workspace_id = p_workspace_id
       AND wm.user_id = p_new_owner_id
  ) THEN
    RAISE EXCEPTION 'Sahiplik yalnızca mevcut bir hane üyesine devredilebilir.'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT pg_catalog.count(*)
    INTO v_target_owned_count
    FROM public.workspaces w
   WHERE w.owner_id = p_new_owner_id
     AND w.type = 'household';

  IF v_target_owned_count >= 10 THEN
    RAISE EXCEPTION 'Hedef kullanıcı en fazla 10 hanenin sahibi olabilir.'
      USING ERRCODE = 'P0001';
  END IF;

  -- Sahiplik devri boyunca L2 constraint trigger'larını bu transaction içinde geçici ertele
  SET CONSTRAINTS public.trg_ws_owner_consistency_workspaces, public.trg_ws_owner_consistency_members DEFERRED;

  -- Önce eski owner admin olur (one_owner_per_workspace unique index korunur)
  UPDATE public.workspace_members wm
     SET role = 'admin'
   WHERE wm.workspace_id = p_workspace_id
     AND wm.user_id = v_uid;

  UPDATE public.workspace_members wm
     SET role = 'owner'
   WHERE wm.workspace_id = p_workspace_id
     AND wm.user_id = p_new_owner_id;

  UPDATE public.workspaces w
     SET owner_id = p_new_owner_id
   WHERE w.id = p_workspace_id;

  -- Devir bittiğinde L2 tutarlılığını hemen doğrula (bekleyen trigger bırakma)
  SET CONSTRAINTS public.trg_ws_owner_consistency_workspaces, public.trg_ws_owner_consistency_members IMMEDIATE;
END;
$$;

REVOKE ALL ON FUNCTION public.transfer_ownership(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.transfer_ownership(uuid, uuid) TO authenticated;

-- -----------------------------------------------------------------------------
-- 8. close_household: FOR UPDATE sonrası owner rolü tekrar doğrulaması
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.close_household(p_workspace_id uuid)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
BEGIN
  IF v_uid IS NULL OR NOT private.has_role(p_workspace_id, ARRAY['owner']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  PERFORM 1
     FROM public.workspaces w
    WHERE w.id = p_workspace_id
      AND w.type = 'household'
      FOR UPDATE;

  IF NOT FOUND OR NOT private.has_role(p_workspace_id, ARRAY['owner']) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.workspaces w
   WHERE w.id = p_workspace_id
     AND w.type = 'household';
END;
$$;

REVOKE ALL ON FUNCTION public.close_household(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.close_household(uuid) TO authenticated;
