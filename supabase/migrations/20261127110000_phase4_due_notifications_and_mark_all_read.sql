-- =============================================================================
-- Faz 4A / Migration 6: Yaklaşan Ödeme Hatırlatmaları (payment_due) ve
-- Toplu Okundu İşaretleme (mark_all_notifications_read)
-- Hedef: PostgreSQL 15+ (lokal PG 17.12)
-- =============================================================================

-- 1. Bildirim uzlaştırma trigger'ını güncelle:
--    - frequency ve amount sütunları da izlenir
--    - payment_due temizliği efektif sonraki vade üzerinden yapılır
--    - okunmuş ve okunmamış geçersiz payment_due bildirimleri birlikte temizlenir
CREATE OR REPLACE FUNCTION private.reconcile_payment_notifications()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_eff_due date;
BEGIN
  -- 1) Artık alıcı olmayan kişilerin tüm bildirimleri silinir
  DELETE FROM public.notifications n
   WHERE n.payment_id = NEW.id
     AND NOT private.is_notification_recipient(NEW.id, n.user_id);

  -- 2) Bitiş tarihi değişti/kaldırıldı veya ödeme pasife alındıysa
  --    eski ending_soon / ending_today bildirimleri (okunmuş + okunmamış) tamamen silinir
  IF NEW.end_date IS DISTINCT FROM OLD.end_date
     OR NEW.end_date IS NULL
     OR NOT NEW.is_active THEN
    DELETE FROM public.notifications n
     WHERE n.payment_id = NEW.id
       AND n.kind IN ('ending_soon', 'ending_today');
  END IF;

  -- 3) Ödeme pasife alındıysa veya 0 TL ücretsiz hâle getirildiyse
  --    tüm payment_due bildirimleri (okunmuş + okunmamış) silinir
  IF NOT NEW.is_active OR NEW.amount <= 0 THEN
    DELETE FROM public.notifications n
     WHERE n.payment_id = NEW.id
       AND n.kind = 'payment_due';
  ELSIF NEW.next_due_date IS DISTINCT FROM OLD.next_due_date
        OR NEW.frequency IS DISTINCT FROM OLD.frequency
        OR NEW.end_date IS DISTINCT FROM OLD.end_date THEN
    -- Tarih, sıklık veya bitiş değiştiyse efektif sonraki vade dışındaki
    -- tüm payment_due bildirimleri (okunmuş + okunmamış) silinir
    v_eff_due := private.compute_next_due_date(
      NEW.next_due_date,
      NEW.frequency,
      NEW.end_date,
      private.today_tr()
    );

    DELETE FROM public.notifications n
     WHERE n.payment_id = NEW.id
       AND n.kind = 'payment_due'
       AND (v_eff_due IS NULL OR n.due_date <> v_eff_due);
  END IF;

  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.reconcile_payment_notifications()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_reconcile_notifications ON public.recurring_payments;

CREATE TRIGGER trg_reconcile_notifications
  AFTER UPDATE OF assigned_to, next_due_date, frequency, end_date, amount, is_active
  ON public.recurring_payments
  FOR EACH ROW EXECUTE FUNCTION private.reconcile_payment_notifications();

-- 2. Yaklaşan ödeme (payment_due) bildirim üretici
--    - Yalnızca aktif, amount > 0 ve süresi dolmamış ödemeler
--    - Efektif sonraki ödeme tarihinden 3 gün önce başlayarak ödeme günü dahil (v_eff - 3 .. v_eff)
--    - Ödeme tarihinden sonra geçmiş tarihli veya gecikti (payment_overdue) bildirimi OLUŞTURULMAZ
--    - Hane alıcı kuralı: assigned_to doluysa yalnızca o üye, NULL ise tüm güncel üyeler
CREATE OR REPLACE FUNCTION private.generate_due_notifications(
  p_user_id  uuid DEFAULT NULL,
  p_ref_date date DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_ref date := COALESCE(p_ref_date, private.today_tr());
BEGIN
  INSERT INTO public.notifications (user_id, workspace_id, payment_id, kind, due_date)
  SELECT wm.user_id, rp.workspace_id, rp.id, 'payment_due', calc.eff_due
    FROM public.recurring_payments rp
    JOIN public.workspace_members wm
      ON wm.workspace_id = rp.workspace_id
    CROSS JOIN LATERAL (
      SELECT private.compute_next_due_date(
        rp.next_due_date,
        rp.frequency,
        rp.end_date,
        v_ref
      ) AS eff_due
    ) calc
   WHERE rp.is_active = true
     AND rp.amount > 0
     AND (rp.end_date IS NULL OR rp.end_date >= v_ref)
     AND calc.eff_due IS NOT NULL
     AND v_ref BETWEEN (calc.eff_due - 3) AND calc.eff_due
     AND (rp.assigned_to IS NULL OR rp.assigned_to = wm.user_id)
     AND (p_user_id IS NULL OR wm.user_id = p_user_id)
  ON CONFLICT (user_id, payment_id, due_date, kind) DO NOTHING;
END;
$$;

REVOKE ALL ON FUNCTION private.generate_due_notifications(uuid, date)
  FROM PUBLIC, anon, authenticated;

-- 3. Ortak bildirim üretici (bitiş tarihi + yaklaşan ödeme)
CREATE OR REPLACE FUNCTION private.generate_all_notifications(
  p_user_id  uuid DEFAULT NULL,
  p_ref_date date DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_ref date := COALESCE(p_ref_date, private.today_tr());
BEGIN
  PERFORM private.generate_ending_notifications(p_user_id, v_ref);
  PERFORM private.generate_due_notifications(p_user_id, v_ref);
END;
$$;

REVOKE ALL ON FUNCTION private.generate_all_notifications(uuid, date)
  FROM PUBLIC, anon, authenticated;

-- 4. İstemci RPC: Uygulama açılışında kendi tüm bildirimlerini senkronize et
CREATE OR REPLACE FUNCTION public.sync_my_notifications()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid    uuid := (SELECT auth.uid());
  v_unread integer;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  PERFORM private.generate_all_notifications(v_uid, private.today_tr());

  SELECT pg_catalog.count(*)::integer
    INTO v_unread
    FROM public.notifications n
   WHERE n.user_id = v_uid
     AND n.read_at IS NULL
     AND private.is_member(n.workspace_id);

  RETURN v_unread;
END;
$$;

REVOKE ALL ON FUNCTION public.sync_my_notifications() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sync_my_notifications() TO authenticated;

-- 5. İstemci RPC: Giriş yapan kullanıcının tüm okunmamış bildirimlerini okundu işaretle
CREATE OR REPLACE FUNCTION public.mark_all_notifications_read()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid     uuid := (SELECT auth.uid());
  v_updated integer;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.notifications n
     SET read_at = pg_catalog.now()
   WHERE n.user_id = v_uid
     AND n.read_at IS NULL
     AND private.is_member(n.workspace_id);

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_all_notifications_read() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mark_all_notifications_read() TO authenticated;

-- 6. Mevcut tek pg_cron görevini idempotent şekilde genişlet (ikinci görev oluşturma)
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
      FROM pg_catalog.pg_available_extensions
     WHERE name = 'pg_cron'
  ) THEN
    CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;

    PERFORM cron.unschedule(jobid)
       FROM cron.job
      WHERE jobname = 'cuzdanim_ending_notifications';

    PERFORM cron.schedule(
      'cuzdanim_ending_notifications',
      '0 6 * * *',
      'SELECT private.generate_all_notifications();'
    );
  END IF;
END $$;
