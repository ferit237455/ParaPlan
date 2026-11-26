-- =============================================================================
-- Faz 1 / Migration 2: Private Yardımcı Fonksiyonlar ve Koruma Trigger'ları
-- Tüm SECURITY DEFINER fonksiyonlarda SET search_path = '' ve açık REVOKE/GRANT
-- =============================================================================

-- 1. RLS yardımcı fonksiyonları (recursive RLS problemini çözer)
CREATE OR REPLACE FUNCTION private.is_member(p_ws uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
      FROM public.workspace_members wm
     WHERE wm.workspace_id = p_ws
       AND wm.user_id = (SELECT auth.uid())
  );
$$;

REVOKE ALL ON FUNCTION private.is_member(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.is_member(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION private.has_role(p_ws uuid, p_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
      FROM public.workspace_members wm
     WHERE wm.workspace_id = p_ws
       AND wm.user_id = (SELECT auth.uid())
       AND wm.role = ANY(p_roles)
  );
$$;

REVOKE ALL ON FUNCTION private.has_role(uuid, text[]) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.has_role(uuid, text[]) TO authenticated;

CREATE OR REPLACE FUNCTION private.shares_workspace(p_user uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
      FROM public.workspace_members a
      JOIN public.workspace_members b
        ON b.workspace_id = a.workspace_id
     WHERE a.user_id = (SELECT auth.uid())
       AND b.user_id = p_user
  );
$$;

REVOKE ALL ON FUNCTION private.shares_workspace(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.shares_workspace(uuid) TO authenticated;

-- 2. Bildirim alıcısı yardımcısı (RLS'de kullanılmaz; GRANT YOK)
CREATE OR REPLACE FUNCTION private.is_notification_recipient(p_payment uuid, p_user uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
      FROM public.recurring_payments rp
      JOIN public.workspace_members wm
        ON wm.workspace_id = rp.workspace_id
       AND wm.user_id      = p_user
     WHERE rp.id = p_payment
       AND (rp.assigned_to IS NULL OR rp.assigned_to = p_user)
  );
$$;

REVOKE ALL ON FUNCTION private.is_notification_recipient(uuid, uuid)
  FROM PUBLIC, anon, authenticated;

-- 3. Güvenli hane kodu üretici (rejection sampling, Base64 yok; GRANT YOK)
CREATE OR REPLACE FUNCTION private.generate_join_code()
RETURNS text
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  result text := '';
  b int;
BEGIN
  WHILE pg_catalog.char_length(result) < 12 LOOP
    b := pg_catalog.get_byte(extensions.gen_random_bytes(1), 0);
    IF b < 248 THEN
      result := result || pg_catalog.substr(alphabet, (b % 31) + 1, 1);
    END IF;
  END LOOP;
  RETURN result;
END;
$$;

REVOKE ALL ON FUNCTION private.generate_join_code()
  FROM PUBLIC, anon, authenticated;

-- 4. updated_at otomatik güncelleyici
CREATE OR REPLACE FUNCTION private.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.set_updated_at()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

CREATE TRIGGER trg_payments_updated_at
  BEFORE UPDATE ON public.recurring_payments
  FOR EACH ROW EXECUTE FUNCTION private.set_updated_at();

-- 5. Yeni kullanıcı kaydında atomik profil + kişisel workspace + owner üyelik
CREATE OR REPLACE FUNCTION private.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_full_name  text;
  v_avatar_raw text;
  v_avatar_url text;
  v_ws_name    text;
  v_ws_id      uuid;
BEGIN
  v_full_name := pg_catalog.left(
    NULLIF(pg_catalog.btrim(NEW.raw_user_meta_data ->> 'full_name'), ''),
    100
  );

  v_avatar_raw := NULLIF(pg_catalog.btrim(NEW.raw_user_meta_data ->> 'avatar_url'), '');
  v_avatar_url := CASE
    WHEN v_avatar_raw IS NOT NULL
         AND v_avatar_raw ~ '^https://'
         AND pg_catalog.char_length(v_avatar_raw) <= 2048
      THEN v_avatar_raw
    ELSE NULL
  END;

  INSERT INTO public.profiles (id, full_name, avatar_url)
  VALUES (NEW.id, v_full_name, v_avatar_url);

  v_ws_name := CASE
    WHEN v_full_name IS NOT NULL THEN pg_catalog.left(v_full_name, 50) || ' - Kişisel'
    ELSE 'Kişisel Cüzdan'
  END;

  INSERT INTO public.workspaces (name, type, owner_id)
  VALUES (v_ws_name, 'personal', NEW.id)
  RETURNING id INTO v_ws_id;

  INSERT INTO public.workspace_members (workspace_id, user_id, role)
  VALUES (v_ws_id, NEW.id, 'owner');

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.handle_new_user()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION private.handle_new_user();

-- 6a. Workspace güncelleme koruması (SECURITY INVOKER: current_user gerçek çağıran roldür)
CREATE OR REPLACE FUNCTION private.protect_workspace_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF NEW.type IS DISTINCT FROM OLD.type THEN
    RAISE EXCEPTION 'Workspace tipi değiştirilemez.' USING ERRCODE = '42501';
  END IF;

  IF NEW.owner_id IS DISTINCT FROM OLD.owner_id
     AND current_user IN ('authenticated', 'anon') THEN
    RAISE EXCEPTION 'Workspace sahibi doğrudan değiştirilemez.' USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.protect_workspace_update()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_protect_workspace_update
  BEFORE UPDATE ON public.workspaces
  FOR EACH ROW EXECUTE FUNCTION private.protect_workspace_update();

-- 6b. Kişisel workspace silme koruması (SECURITY DEFINER: hesap silme cascade'i için profiles kontrolü)
CREATE OR REPLACE FUNCTION private.protect_workspace_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  -- Hesap silme cascade'inde profil satırı önce silindiği için EXISTS false döner ve izin verilir.
  IF OLD.type = 'personal'
     AND EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = OLD.owner_id) THEN
    RAISE EXCEPTION 'Kişisel workspace silinemez.' USING ERRCODE = '42501';
  END IF;

  RETURN OLD;
END;
$$;

REVOKE ALL ON FUNCTION private.protect_workspace_delete()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_protect_workspace_delete
  BEFORE DELETE ON public.workspaces
  FOR EACH ROW EXECUTE FUNCTION private.protect_workspace_delete();

-- 7. Kişisel workspace üyelik koruması (cascade sırasından bağımsız)
CREATE OR REPLACE FUNCTION private.protect_personal_membership()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_ws public.workspaces%ROWTYPE;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT * INTO v_ws FROM public.workspaces WHERE id = NEW.workspace_id;
    IF v_ws.type = 'personal'
       AND (NEW.user_id <> v_ws.owner_id OR NEW.role <> 'owner') THEN
      RAISE EXCEPTION 'Kişisel workspace''e başka üye eklenemez.' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    SELECT * INTO v_ws FROM public.workspaces WHERE id = OLD.workspace_id;
    IF v_ws.type = 'personal'
       AND (NEW.workspace_id <> OLD.workspace_id
            OR NEW.user_id <> OLD.user_id
            OR NEW.role <> OLD.role) THEN
      RAISE EXCEPTION 'Kişisel workspace üyeliği değiştirilemez.' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'DELETE' THEN
    -- Hesap silme cascade'inde profiles satırı tüm child cascade'lerden önce silinir.
    -- Bu nedenle workspaces/workspace_members FK tetiklenme sırası ne olursa olsun
    -- profil artık yoksa silmeye izin verilir; profil duruyorsa engellenir.
    SELECT * INTO v_ws FROM public.workspaces WHERE id = OLD.workspace_id;
    IF FOUND
       AND v_ws.type = 'personal'
       AND EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = OLD.user_id) THEN
      RAISE EXCEPTION 'Kişisel workspace üyeliği silinemez.' USING ERRCODE = '42501';
    END IF;
    RETURN OLD;
  END IF;

  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.protect_personal_membership()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_protect_personal_membership
  BEFORE INSERT OR UPDATE OR DELETE ON public.workspace_members
  FOR EACH ROW EXECUTE FUNCTION private.protect_personal_membership();

-- 7b. Üye haneden ayrıldığında/çıkarıldığında o haneye ait bildirimlerini DB seviyesinde temizle
CREATE OR REPLACE FUNCTION private.cleanup_member_notifications()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  DELETE FROM public.notifications n
   WHERE n.user_id = OLD.user_id
     AND n.workspace_id = OLD.workspace_id;

  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.cleanup_member_notifications()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_cleanup_member_notifications
  AFTER DELETE ON public.workspace_members
  FOR EACH ROW EXECUTE FUNCTION private.cleanup_member_notifications();

-- 8. Başka üyesi olan hanenin owner'ı hesabını silemez (önce devretmeli veya kapatmalı)
CREATE OR REPLACE FUNCTION private.protect_owner_account()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF EXISTS (
    SELECT 1
      FROM public.workspaces w
      JOIN public.workspace_members wm
        ON wm.workspace_id = w.id
     WHERE w.type = 'household'
       AND w.owner_id = OLD.id
       AND wm.user_id <> OLD.id
  ) THEN
    RAISE EXCEPTION 'Başka üyesi olan bir hanenin sahibi olarak hesap silinemez. Önce sahipliği devredin veya haneyi kapatın.'
      USING ERRCODE = '42501';
  END IF;

  RETURN OLD;
END;
$$;

REVOKE ALL ON FUNCTION private.protect_owner_account()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_protect_owner_account
  BEFORE DELETE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION private.protect_owner_account();

-- 9. Katılım kodu yalnızca 'household' tipindeki workspace'lere bağlanabilir
CREATE OR REPLACE FUNCTION private.enforce_household_join_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM public.workspaces w
     WHERE w.id = NEW.workspace_id
       AND w.type = 'household'
  ) THEN
    RAISE EXCEPTION 'Katılım kodu yalnızca hane workspace''leri için oluşturulabilir.'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.enforce_household_join_code()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_enforce_household_join_code
  BEFORE INSERT OR UPDATE OF workspace_id ON public.household_join_codes
  FOR EACH ROW EXECUTE FUNCTION private.enforce_household_join_code();

-- 10. Ödeme workspace'i değiştirilemez; created_by yalnız FK SET NULL ile NULL olabilir
-- SECURITY INVOKER: current_user gerçek çağıran roldür (authenticated/anon için created_by zorlanır)
CREATE OR REPLACE FUNCTION private.lock_payment_workspace()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF current_user IN ('authenticated', 'anon') THEN
      NEW.created_by := (SELECT auth.uid());
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF NEW.workspace_id IS DISTINCT FROM OLD.workspace_id THEN
      RAISE EXCEPTION 'Ödemenin çalışma alanı değiştirilemez.' USING ERRCODE = '42501';
    END IF;

    IF NEW.created_by IS DISTINCT FROM OLD.created_by
       AND NEW.created_by IS NOT NULL THEN
      RAISE EXCEPTION 'Ödemeyi oluşturan kullanıcı değiştirilemez.' USING ERRCODE = '42501';
    END IF;

    RETURN NEW;
  END IF;

  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.lock_payment_workspace()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_lock_payment_workspace
  BEFORE INSERT OR UPDATE ON public.recurring_payments
  FOR EACH ROW EXECUTE FUNCTION private.lock_payment_workspace();

-- 11. Atama, vade veya aktiflik değiştiğinde bildirim uzlaştırma
CREATE OR REPLACE FUNCTION private.reconcile_payment_notifications()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  -- 1) Artık alıcı olmayan kişilerin bildirimleri (okunmuş/okunmamış) silinir
  DELETE FROM public.notifications n
   WHERE n.payment_id = NEW.id
     AND NOT private.is_notification_recipient(NEW.id, n.user_id);

  -- 2) Vade değiştiyse veya ödeme pasifleştiyse geçersiz okunmamışlar silinir
  IF NEW.next_due_date IS DISTINCT FROM OLD.next_due_date OR NOT NEW.is_active THEN
    DELETE FROM public.notifications n
     WHERE n.payment_id = NEW.id
       AND n.read_at IS NULL
       AND (NOT NEW.is_active OR n.due_date <> NEW.next_due_date);
  END IF;

  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.reconcile_payment_notifications()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER trg_reconcile_notifications
  AFTER UPDATE OF assigned_to, next_due_date, is_active ON public.recurring_payments
  FOR EACH ROW EXECUTE FUNCTION private.reconcile_payment_notifications();
