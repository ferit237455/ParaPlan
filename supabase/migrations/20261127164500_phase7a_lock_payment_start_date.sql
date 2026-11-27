-- =============================================================================
-- Faz 7A / Migration 10 (M1): recurring_payments.start_date UPDATE Koruması
--
-- Ürün Kararı:
-- - start_date yalnızca ödeme oluşturulurken belirlenir; düzenlemede değiştirilemez.
-- - Derinlemesine savunma:
--   1) authenticated rolünden start_date kolon bazlı UPDATE izni kaldırılır.
--   2) private.lock_payment_workspace() trigger'ı start_date değişimini 42501 ile reddeder.
-- =============================================================================

-- 1. Kolon bazlı UPDATE iznini yalnızca start_date için geri al (diğer 10 kolon korunur)
REVOKE UPDATE (start_date) ON public.recurring_payments FROM authenticated;

-- 2. Trigger seviyesinde de start_date değişmezliğini garanti altına al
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

    IF NEW.start_date IS DISTINCT FROM OLD.start_date THEN
      RAISE EXCEPTION 'Ödemenin başlangıç tarihi değiştirilemez.' USING ERRCODE = '42501';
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
