-- =============================================================================
-- Faz 5A / Migration 7: Hane (Household) RPC'leri, Analizler ve L2 Tutarlılık
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. L2 Sahiplik Tutarlılığı Constraint Trigger'ı (DEFERRABLE INITIALLY IMMEDIATE)
--    Her workspace için workspaces.owner_id ile workspace_members(role='owner')
--    birebir eşleşmeli ve tam olarak 1 owner bulunmalıdır.
--    Workspace silinirken (cascade) satır artık yoksa izin verir.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.enforce_workspace_owner_consistency()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_ws_id         uuid;
  v_owner_id      uuid;
  v_owner_count   bigint;
  v_owner_matches boolean;
BEGIN
  IF TG_TABLE_NAME = 'workspaces' THEN
    v_ws_id := NEW.id;
  ELSE
    v_ws_id := COALESCE(NEW.workspace_id, OLD.workspace_id);
  END IF;

  SELECT w.owner_id
    INTO v_owner_id
    FROM public.workspaces w
   WHERE w.id = v_ws_id;

  -- Workspace silindiyse (close_household) veya owner profili hesap silme cascade'indeyse atla
  IF NOT FOUND
     OR NOT EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = v_owner_id) THEN
    RETURN NULL;
  END IF;

  SELECT
    pg_catalog.count(*),
    COALESCE(pg_catalog.bool_or(wm.user_id = v_owner_id), false)
    INTO v_owner_count, v_owner_matches
    FROM public.workspace_members wm
   WHERE wm.workspace_id = v_ws_id
     AND wm.role = 'owner';

  IF v_owner_count <> 1 OR NOT v_owner_matches THEN
    RAISE EXCEPTION 'Workspace sahibi ile owner üyeliği tutarsız.'
      USING ERRCODE = '23514';
  END IF;

  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.enforce_workspace_owner_consistency()
  FROM PUBLIC, anon, authenticated;

CREATE CONSTRAINT TRIGGER trg_ws_owner_consistency_workspaces
  AFTER UPDATE OF owner_id ON public.workspaces
  DEFERRABLE INITIALLY IMMEDIATE
  FOR EACH ROW
  EXECUTE FUNCTION private.enforce_workspace_owner_consistency();

CREATE CONSTRAINT TRIGGER trg_ws_owner_consistency_members
  AFTER INSERT OR UPDATE OF workspace_id, user_id, role OR DELETE ON public.workspace_members
  DEFERRABLE INITIALLY IMMEDIATE
  FOR EACH ROW
  EXECUTE FUNCTION private.enforce_workspace_owner_consistency();

-- -----------------------------------------------------------------------------
-- 2. Hane Oluşturma (atomik: hane + owner üyelik + ilk katılım kodu)
--    Kullanıcı başına en fazla 10 sahip olunan hane (advisory lock ile yarış korumalı)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_household(p_name text)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid         uuid := (SELECT auth.uid());
  v_clean_name  text := pg_catalog.btrim(COALESCE(p_name, ''));
  v_owned_count bigint;
  v_ws_id       uuid;
  v_code        text;
  v_attempt     integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  IF pg_catalog.char_length(v_clean_name) < 1 OR pg_catalog.char_length(v_clean_name) > 60 THEN
    RAISE EXCEPTION 'Hane adı 1 ile 60 karakter arasında olmalıdır.' USING ERRCODE = '22023';
  END IF;

  -- Aynı kullanıcının eşzamanlı isteklerle 10 hane sınırını aşmasını engelle (L3)
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('create_household:' || v_uid::text, 0)
  );

  SELECT pg_catalog.count(*)
    INTO v_owned_count
    FROM public.workspaces w
   WHERE w.owner_id = v_uid
     AND w.type = 'household';

  IF v_owned_count >= 10 THEN
    RAISE EXCEPTION 'En fazla 10 hanenin sahibi olabilirsiniz.' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.workspaces (name, type, owner_id)
  VALUES (v_clean_name, 'household', v_uid)
  RETURNING id INTO v_ws_id;

  INSERT INTO public.workspace_members (workspace_id, user_id, role)
  VALUES (v_ws_id, v_uid, 'owner');

  LOOP
    v_attempt := v_attempt + 1;
    v_code := private.generate_join_code();
    BEGIN
      INSERT INTO public.household_join_codes (workspace_id, code, is_active, created_by)
      VALUES (v_ws_id, v_code, true, v_uid);
      EXIT;
    EXCEPTION WHEN unique_violation THEN
      IF v_attempt >= 5 THEN
        RAISE EXCEPTION 'Katılım kodu üretilemedi. Lütfen tekrar deneyin.' USING ERRCODE = 'P0001';
      END IF;
    END;
  END LOOP;

  RETURN pg_catalog.jsonb_build_object(
    'workspace_id', v_ws_id,
    'name',         v_clean_name,
    'code',         v_code
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_household(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_household(text) TO authenticated;

-- -----------------------------------------------------------------------------
-- 3. Katılım Koduyla Haneye Katılma
--    Hata fırlatmak yerine JSON status döner -> join_code_attempts rollback olmaz.
--    Hız sınırı: 15 dk'da >=5 veya 24 saatte >=20 hatalı deneme -> 'rate_limited'.
--    20 üye sınırı: hedef workspaces satırı FOR UPDATE ile kilitlenir (L3).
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

  -- Aynı kullanıcının paralel kod denemelerini sıraya al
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

  -- Hedef haneyi kilitle: farklı kullanıcıların eşzamanlı 20 üye sınırını aşmasını engelle (L3)
  PERFORM 1
     FROM public.workspaces w
    WHERE w.id = v_ws_id
      FOR UPDATE;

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
-- 4. Katılım Kodu Görüntüleme (Yalnızca Owner)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_join_code(p_workspace_id uuid)
RETURNS text
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid  uuid := (SELECT auth.uid());
  v_code text;
BEGIN
  IF v_uid IS NULL
     OR NOT private.has_role(p_workspace_id, ARRAY['owner'])
     OR NOT EXISTS (
       SELECT 1
         FROM public.workspaces w
        WHERE w.id = p_workspace_id
          AND w.type = 'household'
     ) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  SELECT c.code
    INTO v_code
    FROM public.household_join_codes c
   WHERE c.workspace_id = p_workspace_id
     AND c.is_active = true;

  RETURN v_code;
END;
$$;

REVOKE ALL ON FUNCTION public.get_join_code(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_join_code(uuid) TO authenticated;

-- -----------------------------------------------------------------------------
-- 5. Katılım Kodu Yenileme (Yalnızca Owner, FOR UPDATE ile atomik)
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

  IF NOT FOUND THEN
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
-- 6. Katılım Kodu Devre Dışı Bırakma (Yalnızca Owner)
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

  IF NOT FOUND THEN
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
-- 7. Haneden Ayrılma (Owner doğrudan ayrılamaz; kişisel alandan ayrılınamaz)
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
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM public.workspaces w
     WHERE w.id = p_workspace_id
       AND w.type = 'household'
  ) THEN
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
-- 8. Üye Çıkarma (Owner: admin/member çıkarabilir; Admin: yalnızca member)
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
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM public.workspaces w
     WHERE w.id = p_workspace_id
       AND w.type = 'household'
  ) THEN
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
-- 9. Üye Rolü Değiştirme (Yalnızca Owner; admin <-> member; owner atanamaz)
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
  IF v_uid IS NULL
     OR NOT private.has_role(p_workspace_id, ARRAY['owner'])
     OR NOT EXISTS (
       SELECT 1
         FROM public.workspaces w
        WHERE w.id = p_workspace_id
          AND w.type = 'household'
     ) THEN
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
-- 10. Sahiplik Devri (Yalnızca Owner; tek transaction, L2 trigger doğrulamalı)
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

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  IF p_new_owner_id IS NULL OR p_new_owner_id = v_uid THEN
    RAISE EXCEPTION 'Geçerli bir hedef üye seçmelisiniz.' USING ERRCODE = '22023';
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
-- 11. Haneyi Kapatma / Silme (Yalnızca Owner; kişisel alan kesinlikle silinemez)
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

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.workspaces w
   WHERE w.id = p_workspace_id
     AND w.type = 'household';
END;
$$;

REVOKE ALL ON FUNCTION public.close_household(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.close_household(uuid) TO authenticated;

-- -----------------------------------------------------------------------------
-- 12. Hanelerim Listesi (Yalnızca oturum açmış kullanıcının üyesi olduğu haneler)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_my_households()
RETURNS TABLE (
  id                   uuid,
  name                 text,
  owner_id             uuid,
  my_role              text,
  member_count         integer,
  active_payment_count integer,
  monthly_total        text,
  created_at           timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid   uuid := (SELECT auth.uid());
  v_today date := private.today_tr();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  WITH my_households AS (
    SELECT
      w.id,
      w.name,
      w.owner_id,
      wm.role AS my_role,
      w.created_at
    FROM public.workspace_members wm
    JOIN public.workspaces w
      ON w.id = wm.workspace_id
   WHERE wm.user_id = v_uid
     AND w.type = 'household'
  ),
  member_counts AS (
    SELECT
      wm.workspace_id,
      pg_catalog.count(*)::integer AS cnt
    FROM public.workspace_members wm
    JOIN my_households mh
      ON mh.id = wm.workspace_id
   GROUP BY wm.workspace_id
  ),
  payment_stats AS (
    SELECT
      rp.workspace_id,
      pg_catalog.count(*)::integer AS active_cnt,
      pg_catalog.round(
        COALESCE(
          pg_catalog.sum(
            CASE rp.frequency
              WHEN 'monthly'     THEN rp.amount
              WHEN 'quarterly'   THEN rp.amount / 3.0
              WHEN 'semi_annual' THEN rp.amount / 6.0
              WHEN 'annual'      THEN rp.amount / 12.0
            END
          ),
          0
        ),
        2
      )::text AS monthly_sum
    FROM public.recurring_payments rp
    JOIN my_households mh
      ON mh.id = rp.workspace_id
   WHERE rp.is_active = true
     AND (rp.end_date IS NULL OR rp.end_date >= v_today)
   GROUP BY rp.workspace_id
  )
  SELECT
    mh.id,
    mh.name,
    mh.owner_id,
    mh.my_role,
    COALESCE(mc.cnt, 0)         AS member_count,
    COALESCE(ps.active_cnt, 0)  AS active_payment_count,
    COALESCE(ps.monthly_sum, '0.00') AS monthly_total,
    mh.created_at
  FROM my_households mh
  LEFT JOIN member_counts mc ON mc.workspace_id = mh.id
  LEFT JOIN payment_stats ps ON ps.workspace_id = mh.id
  ORDER BY mh.created_at ASC, mh.name ASC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_households() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_households() TO authenticated;

-- -----------------------------------------------------------------------------
-- 13. Hane Detayı ve 2 Sade Analiz (Yalnızca mevcut üyeler erişebilir)
--     - Kategori dağılımı (aylık eşdeğer, amount > 0)
--     - Üyelere atanmış aylık sorumluluk + ayrı atanmamış (ortak) satırı
--     - Minimal üye bilgisi (user_id, full_name, role, joined_at)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_household_detail(p_workspace_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid   uuid := (SELECT auth.uid());
  v_today date := private.today_tr();
  v_ws    public.workspaces%ROWTYPE;
  v_role  text;
  v_res   jsonb;
BEGIN
  IF v_uid IS NULL OR NOT private.is_member(p_workspace_id) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  SELECT *
    INTO v_ws
    FROM public.workspaces w
   WHERE w.id = p_workspace_id
     AND w.type = 'household';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  SELECT wm.role
    INTO v_role
    FROM public.workspace_members wm
   WHERE wm.workspace_id = p_workspace_id
     AND wm.user_id = v_uid;

  WITH active_rows AS (
    SELECT
      rp.id,
      rp.category,
      rp.amount,
      rp.assigned_to,
      CASE rp.frequency
        WHEN 'monthly'     THEN rp.amount
        WHEN 'quarterly'   THEN rp.amount / 3.0
        WHEN 'semi_annual' THEN rp.amount / 6.0
        WHEN 'annual'      THEN rp.amount / 12.0
      END AS monthly_eq
    FROM public.recurring_payments rp
   WHERE rp.workspace_id = p_workspace_id
     AND rp.is_active = true
     AND (rp.end_date IS NULL OR rp.end_date >= v_today)
  ),
  totals AS (
    SELECT
      pg_catalog.count(*)::integer AS active_payment_count,
      pg_catalog.round(COALESCE(pg_catalog.sum(monthly_eq), 0), 2)::text        AS monthly_total,
      pg_catalog.round(COALESCE(pg_catalog.sum(monthly_eq), 0) * 12.0, 2)::text AS yearly_total
    FROM active_rows
  ),
  cat_agg AS (
    SELECT
      ar.category,
      pg_catalog.round(pg_catalog.sum(ar.monthly_eq), 2)::text AS monthly_total,
      pg_catalog.count(*)::integer AS item_count
    FROM active_rows ar
   WHERE ar.amount > 0
   GROUP BY ar.category
   ORDER BY pg_catalog.sum(ar.monthly_eq) DESC, ar.category ASC
  ),
  assignee_agg AS (
    SELECT
      ar.assigned_to AS user_id,
      CASE
        WHEN ar.assigned_to IS NULL THEN 'Ortak (Atanmamış)'
        ELSE COALESCE(NULLIF(pg_catalog.btrim(p.full_name), ''), 'Hane Üyesi')
      END AS full_name,
      (ar.assigned_to IS NULL) AS is_unassigned,
      pg_catalog.round(pg_catalog.sum(ar.monthly_eq), 2)::text AS monthly_total,
      pg_catalog.count(*)::integer AS item_count,
      pg_catalog.sum(ar.monthly_eq) AS raw_monthly
    FROM active_rows ar
    LEFT JOIN public.profiles p
      ON p.id = ar.assigned_to
   WHERE ar.amount > 0
   GROUP BY ar.assigned_to, p.full_name
   ORDER BY (ar.assigned_to IS NULL) ASC, pg_catalog.sum(ar.monthly_eq) DESC, full_name ASC
  ),
  member_rows AS (
    SELECT
      wm.user_id,
      COALESCE(NULLIF(pg_catalog.btrim(p.full_name), ''), 'Hane Üyesi') AS full_name,
      wm.role,
      wm.joined_at
    FROM public.workspace_members wm
    JOIN public.profiles p
      ON p.id = wm.user_id
   WHERE wm.workspace_id = p_workspace_id
   ORDER BY
     CASE wm.role
       WHEN 'owner'  THEN 1
       WHEN 'admin'  THEN 2
       ELSE 3
     END,
     wm.joined_at ASC
  )
  SELECT pg_catalog.jsonb_build_object(
    'id',                   v_ws.id,
    'name',                 v_ws.name,
    'owner_id',             v_ws.owner_id,
    'my_role',              v_role,
    'created_at',           v_ws.created_at,
    'member_count',         (SELECT pg_catalog.count(*)::integer FROM member_rows),
    'active_payment_count', (SELECT active_payment_count FROM totals),
    'monthly_total',        (SELECT monthly_total FROM totals),
    'yearly_total',         (SELECT yearly_total FROM totals),
    'category_breakdown',   COALESCE(
                              (SELECT pg_catalog.jsonb_agg(
                                 pg_catalog.jsonb_build_object(
                                   'category',      c.category,
                                   'monthly_total', c.monthly_total,
                                   'item_count',    c.item_count
                                 )
                               ) FROM cat_agg c),
                              '[]'::jsonb
                            ),
    'assignee_breakdown',   COALESCE(
                              (SELECT pg_catalog.jsonb_agg(
                                 pg_catalog.jsonb_build_object(
                                   'user_id',       a.user_id,
                                   'full_name',     a.full_name,
                                   'is_unassigned', a.is_unassigned,
                                   'monthly_total', a.monthly_total,
                                   'item_count',    a.item_count
                                 )
                               ) FROM assignee_agg a),
                              '[]'::jsonb
                            ),
    'members',              COALESCE(
                              (SELECT pg_catalog.jsonb_agg(
                                 pg_catalog.jsonb_build_object(
                                   'user_id',   m.user_id,
                                   'full_name', m.full_name,
                                   'role',      m.role,
                                   'joined_at', m.joined_at
                                 )
                               ) FROM member_rows m),
                              '[]'::jsonb
                            )
  )
  INTO v_res;

  RETURN v_res;
END;
$$;

REVOKE ALL ON FUNCTION public.get_household_detail(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_household_detail(uuid) TO authenticated;
