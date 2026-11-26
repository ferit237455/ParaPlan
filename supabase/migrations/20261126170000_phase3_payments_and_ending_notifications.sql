-- =============================================================================
-- Faz 3 / Migration 4: Kişisel Ödemeler, Dashboard Özeti ve Bitiş Bildirimleri
-- Hedef: PostgreSQL 15+ (lokal PG 17.12)
-- =============================================================================

-- 1. Ücretsiz (0 TL) ödeme/deneme desteği: amount >= 0
ALTER TABLE public.recurring_payments
  DROP CONSTRAINT recurring_payments_amount_check;

ALTER TABLE public.recurring_payments
  ADD CONSTRAINT recurring_payments_amount_check CHECK (amount >= 0);

-- 2. Bitiş tarihi bildirim türleri: ending_soon, ending_today
ALTER TABLE public.notifications
  DROP CONSTRAINT notifications_kind_check;

ALTER TABLE public.notifications
  ADD CONSTRAINT notifications_kind_check
  CHECK (kind IN ('payment_due', 'payment_overdue', 'ending_soon', 'ending_today'));

-- 3. Merkezi Türkiye tarihi (Europe/Istanbul — gece 00:00-02:59 UTC farkı yok)
CREATE OR REPLACE FUNCTION private.today_tr()
RETURNS date
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT (pg_catalog.now() AT TIME ZONE 'Europe/Istanbul')::date;
$$;

REVOKE ALL ON FUNCTION private.today_tr() FROM PUBLIC, anon, authenticated;

-- 4. Otomatik sonraki ödeme tarihi (O(1), 31'i kaymasız, artık yıl uyumlu)
CREATE OR REPLACE FUNCTION private.compute_next_due_date(
  p_anchor    date,
  p_frequency text,
  p_end_date  date DEFAULT NULL,
  p_ref       date DEFAULT NULL
)
RETURNS date
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  v_ref       date := COALESCE(p_ref, private.today_tr());
  v_candidate date;
  v_months    integer;
  v_steps     integer;
  v_years     integer;
BEGIN
  -- Aboneliğin bitiş tarihi gerçekten geçmişse sonraki ödeme tarihi yok
  IF p_end_date IS NOT NULL AND p_end_date < v_ref THEN
    RETURN NULL;
  END IF;

  IF p_anchor >= v_ref THEN
    v_candidate := p_anchor;
  ELSE
    CASE p_frequency
      WHEN 'weekly' THEN
        v_steps := ((v_ref - p_anchor) + 6) / 7;
        v_candidate := p_anchor + (v_steps * 7);

      WHEN 'monthly' THEN
        v_months :=
          (EXTRACT(YEAR FROM v_ref)::integer - EXTRACT(YEAR FROM p_anchor)::integer) * 12
          + (EXTRACT(MONTH FROM v_ref)::integer - EXTRACT(MONTH FROM p_anchor)::integer);
        v_candidate := (p_anchor + pg_catalog.make_interval(months => v_months))::date;
        IF v_candidate < v_ref THEN
          v_candidate := (p_anchor + pg_catalog.make_interval(months => v_months + 1))::date;
        END IF;

      WHEN 'quarterly' THEN
        v_months :=
          (EXTRACT(YEAR FROM v_ref)::integer - EXTRACT(YEAR FROM p_anchor)::integer) * 12
          + (EXTRACT(MONTH FROM v_ref)::integer - EXTRACT(MONTH FROM p_anchor)::integer);
        v_steps := v_months / 3;
        v_candidate := (p_anchor + pg_catalog.make_interval(months => v_steps * 3))::date;
        IF v_candidate < v_ref THEN
          v_candidate := (p_anchor + pg_catalog.make_interval(months => (v_steps + 1) * 3))::date;
        END IF;

      WHEN 'semi_annual' THEN
        v_months :=
          (EXTRACT(YEAR FROM v_ref)::integer - EXTRACT(YEAR FROM p_anchor)::integer) * 12
          + (EXTRACT(MONTH FROM v_ref)::integer - EXTRACT(MONTH FROM p_anchor)::integer);
        v_steps := v_months / 6;
        v_candidate := (p_anchor + pg_catalog.make_interval(months => v_steps * 6))::date;
        IF v_candidate < v_ref THEN
          v_candidate := (p_anchor + pg_catalog.make_interval(months => (v_steps + 1) * 6))::date;
        END IF;

      WHEN 'annual' THEN
        v_years := EXTRACT(YEAR FROM v_ref)::integer - EXTRACT(YEAR FROM p_anchor)::integer;
        v_candidate := (p_anchor + pg_catalog.make_interval(years => v_years))::date;
        IF v_candidate < v_ref THEN
          v_candidate := (p_anchor + pg_catalog.make_interval(years => v_years + 1))::date;
        END IF;

      ELSE
        RAISE EXCEPTION 'Geçersiz ödeme sıklığı.' USING ERRCODE = '22023';
    END CASE;
  END IF;

  -- Abonelik hâlâ devam ediyor olabilir ama sonraki yenileme bitiş tarihinden sonra ise yenileme yok
  IF p_end_date IS NOT NULL AND v_candidate > p_end_date THEN
    RETURN NULL;
  END IF;

  RETURN v_candidate;
END;
$$;

REVOKE ALL ON FUNCTION private.compute_next_due_date(date, text, date, date)
  FROM PUBLIC, anon, authenticated;

-- 5. Bildirim uzlaştırma trigger'ını end_date desteğiyle güncelle
CREATE OR REPLACE FUNCTION private.reconcile_payment_notifications()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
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

  -- 3) Vade değiştiyse veya ödeme pasifleştiyse geçersiz okunmamış vade bildirimleri silinir
  IF NEW.next_due_date IS DISTINCT FROM OLD.next_due_date OR NOT NEW.is_active THEN
    DELETE FROM public.notifications n
     WHERE n.payment_id = NEW.id
       AND n.read_at IS NULL
       AND n.kind IN ('payment_due', 'payment_overdue')
       AND (NOT NEW.is_active OR n.due_date <> NEW.next_due_date);
  END IF;

  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.reconcile_payment_notifications()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_reconcile_notifications ON public.recurring_payments;

CREATE TRIGGER trg_reconcile_notifications
  AFTER UPDATE OF assigned_to, next_due_date, end_date, is_active ON public.recurring_payments
  FOR EACH ROW EXECUTE FUNCTION private.reconcile_payment_notifications();

-- 6. Bitiş tarihi bildirim üretici (hem pg_cron hem sync_my_notifications için ortak)
CREATE OR REPLACE FUNCTION private.generate_ending_notifications(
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
  -- 3 gün öncesi penceresi (end_date - 3 .. end_date - 1) → ending_soon
  INSERT INTO public.notifications (user_id, workspace_id, payment_id, kind, due_date)
  SELECT wm.user_id, rp.workspace_id, rp.id, 'ending_soon', rp.end_date
    FROM public.recurring_payments rp
    JOIN public.workspace_members wm
      ON wm.workspace_id = rp.workspace_id
   WHERE rp.is_active = true
     AND rp.end_date IS NOT NULL
     AND v_ref BETWEEN (rp.end_date - 3) AND (rp.end_date - 1)
     AND (rp.assigned_to IS NULL OR rp.assigned_to = wm.user_id)
     AND (p_user_id IS NULL OR wm.user_id = p_user_id)
  ON CONFLICT (user_id, payment_id, due_date, kind) DO NOTHING;

  -- Bitiş günü ve (auto-pause / kapalı kalma durumu için) sonraki 7 günlük tamamlama penceresi → ending_today
  INSERT INTO public.notifications (user_id, workspace_id, payment_id, kind, due_date)
  SELECT wm.user_id, rp.workspace_id, rp.id, 'ending_today', rp.end_date
    FROM public.recurring_payments rp
    JOIN public.workspace_members wm
      ON wm.workspace_id = rp.workspace_id
   WHERE rp.is_active = true
     AND rp.end_date IS NOT NULL
     AND v_ref BETWEEN rp.end_date AND (rp.end_date + 7)
     AND (rp.assigned_to IS NULL OR rp.assigned_to = wm.user_id)
     AND (p_user_id IS NULL OR wm.user_id = p_user_id)
  ON CONFLICT (user_id, payment_id, due_date, kind) DO NOTHING;
END;
$$;

REVOKE ALL ON FUNCTION private.generate_ending_notifications(uuid, date)
  FROM PUBLIC, anon, authenticated;

-- 7. İstemci RPC: Uygulama açılışında kendi bildirimlerini senkronize et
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

  PERFORM private.generate_ending_notifications(v_uid, private.today_tr());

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

-- 8. İstemci RPC: Tek bildirimi okundu işaretle
CREATE OR REPLACE FUNCTION public.mark_notification_read(p_notification_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.notifications n
     SET read_at = COALESCE(n.read_at, pg_catalog.now())
   WHERE n.id = p_notification_id
     AND n.user_id = v_uid
     AND private.is_member(n.workspace_id);
END;
$$;

REVOKE ALL ON FUNCTION public.mark_notification_read(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mark_notification_read(uuid) TO authenticated;

-- 9. İstemci RPC: Workspace dashboard özeti + 2 pasta grafik dağılımı + yaklaşan ödemeler
CREATE OR REPLACE FUNCTION public.get_workspace_dashboard(p_workspace_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid   uuid := (SELECT auth.uid());
  v_today date := private.today_tr();
  v_res   jsonb;
BEGIN
  IF v_uid IS NULL OR NOT private.is_member(p_workspace_id) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  WITH active_rows AS (
    SELECT
      rp.id,
      rp.name,
      rp.category,
      rp.amount,
      rp.frequency,
      rp.end_date,
      private.compute_next_due_date(rp.next_due_date, rp.frequency, rp.end_date, v_today)
        AS effective_next_due_date,
      CASE rp.frequency
        WHEN 'weekly'      THEN rp.amount * 52.0 / 12.0
        WHEN 'monthly'     THEN rp.amount
        WHEN 'quarterly'   THEN rp.amount / 3.0
        WHEN 'semi_annual' THEN rp.amount / 6.0
        WHEN 'annual'      THEN rp.amount / 12.0
      END AS monthly_eq,
      CASE rp.frequency
        WHEN 'weekly'      THEN rp.amount * 52.0
        WHEN 'monthly'     THEN rp.amount * 12.0
        WHEN 'quarterly'   THEN rp.amount * 4.0
        WHEN 'semi_annual' THEN rp.amount * 2.0
        WHEN 'annual'      THEN rp.amount
      END AS yearly_eq
    FROM public.recurring_payments rp
   WHERE rp.workspace_id = p_workspace_id
     AND rp.is_active = true
     AND (rp.end_date IS NULL OR rp.end_date >= v_today)
  ),
  totals AS (
    SELECT
      pg_catalog.count(*)::integer AS active_count,
      pg_catalog.round(COALESCE(pg_catalog.sum(monthly_eq), 0), 2)::text AS monthly_total,
      pg_catalog.round(COALESCE(pg_catalog.sum(yearly_eq), 0), 2)::text  AS yearly_total
    FROM active_rows
  ),
  cat_agg AS (
    SELECT
      category,
      pg_catalog.round(pg_catalog.sum(monthly_eq), 2) AS cat_monthly,
      pg_catalog.count(*)::integer AS item_count
    FROM active_rows
   WHERE amount > 0
   GROUP BY category
   ORDER BY pg_catalog.sum(monthly_eq) DESC, category ASC
  ),
  ranked_payments AS (
    SELECT
      id,
      name,
      category,
      monthly_eq,
      row_number() OVER (ORDER BY monthly_eq DESC, name ASC, id ASC) AS rn
    FROM active_rows
   WHERE amount > 0
  ),
  pay_slices AS (
    SELECT
      id,
      name,
      category,
      pg_catalog.round(monthly_eq, 2) AS slice_monthly,
      false AS is_other,
      rn AS sort_order
    FROM ranked_payments
   WHERE rn <= 5
    UNION ALL
    SELECT
      NULL::uuid AS id,
      'Diğer ödemeler'::text AS name,
      NULL::text AS category,
      pg_catalog.round(pg_catalog.sum(monthly_eq), 2) AS slice_monthly,
      true AS is_other,
      6 AS sort_order
    FROM ranked_payments
   WHERE rn > 5
  HAVING pg_catalog.count(*) > 0
  ),
  upcoming AS (
    SELECT
      id,
      name,
      category,
      amount::text AS amount,
      frequency,
      effective_next_due_date,
      (effective_next_due_date - v_today)::integer AS days_until,
      end_date
    FROM active_rows
   WHERE effective_next_due_date IS NOT NULL
     AND effective_next_due_date >= v_today
   ORDER BY effective_next_due_date ASC, name ASC
   LIMIT 5
  )
  SELECT pg_catalog.jsonb_build_object(
    'today', v_today,
    'active_count', (SELECT active_count FROM totals),
    'monthly_total', (SELECT monthly_total FROM totals),
    'yearly_total', (SELECT yearly_total FROM totals),
    'by_category', COALESCE(
      (SELECT pg_catalog.jsonb_agg(
         pg_catalog.jsonb_build_object(
           'category', category,
           'monthly_total', cat_monthly::text,
           'count', item_count
         )
       ) FROM cat_agg),
      '[]'::jsonb
    ),
    'by_payment', COALESCE(
      (SELECT pg_catalog.jsonb_agg(
         pg_catalog.jsonb_build_object(
           'id', id,
           'name', name,
           'category', category,
           'monthly_total', slice_monthly::text,
           'is_other', is_other
         ) ORDER BY sort_order ASC
       ) FROM pay_slices),
      '[]'::jsonb
    ),
    'upcoming_payments', COALESCE(
      (SELECT pg_catalog.jsonb_agg(
         pg_catalog.jsonb_build_object(
           'id', id,
           'name', name,
           'category', category,
           'amount', amount,
           'frequency', frequency,
           'effective_next_due_date', effective_next_due_date,
           'days_until', days_until,
           'end_date', end_date
         )
       ) FROM upcoming),
      '[]'::jsonb
    )
  ) INTO v_res;

  RETURN v_res;
END;
$$;

REVOKE ALL ON FUNCTION public.get_workspace_dashboard(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_workspace_dashboard(uuid) TO authenticated;

-- 10. İstemci RPC: Workspace ödeme listesi (tek kaynaklı efektif tarih ve süresi doldu durumu)
CREATE OR REPLACE FUNCTION public.get_workspace_payments(p_workspace_id uuid)
RETURNS TABLE (
  id                      uuid,
  workspace_id            uuid,
  created_by              uuid,
  assigned_to             uuid,
  name                    text,
  category                text,
  amount                  text,
  frequency               text,
  start_date              date,
  next_due_date           date,
  end_date                date,
  effective_next_due_date date,
  is_expired              boolean,
  monthly_equivalent      text,
  is_active               boolean,
  notes                   text,
  created_at              timestamptz,
  updated_at              timestamptz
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
  IF v_uid IS NULL OR NOT private.is_member(p_workspace_id) THEN
    RAISE EXCEPTION 'Yetkisiz erişim.' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    rp.id,
    rp.workspace_id,
    rp.created_by,
    rp.assigned_to,
    rp.name,
    rp.category,
    rp.amount::text AS amount,
    rp.frequency,
    rp.start_date,
    rp.next_due_date,
    rp.end_date,
    private.compute_next_due_date(rp.next_due_date, rp.frequency, rp.end_date, v_today)
      AS effective_next_due_date,
    (rp.end_date IS NOT NULL AND rp.end_date < v_today) AS is_expired,
    pg_catalog.round(
      CASE rp.frequency
        WHEN 'weekly'      THEN rp.amount * 52.0 / 12.0
        WHEN 'monthly'     THEN rp.amount
        WHEN 'quarterly'   THEN rp.amount / 3.0
        WHEN 'semi_annual' THEN rp.amount / 6.0
        WHEN 'annual'      THEN rp.amount / 12.0
      END,
      2
    )::text AS monthly_equivalent,
    rp.is_active,
    rp.notes,
    rp.created_at,
    rp.updated_at
  FROM public.recurring_payments rp
 WHERE rp.workspace_id = p_workspace_id
 ORDER BY
   rp.is_active DESC,
   (rp.end_date IS NOT NULL AND rp.end_date < v_today) ASC,
   private.compute_next_due_date(rp.next_due_date, rp.frequency, rp.end_date, v_today) ASC NULLS LAST,
   rp.name ASC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_workspace_payments(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_workspace_payments(uuid) TO authenticated;

-- 11. İdempotent pg_cron günlük görevi (06:00 UTC = 09:00 Europe/Istanbul)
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
      'SELECT private.generate_ending_notifications();'
    );
  END IF;
END $$;
