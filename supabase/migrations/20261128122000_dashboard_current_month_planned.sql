-- =============================================================================
-- Migration 12: Dashboard "Bu Ay Planlanan Ödemeler" Hesaplaması
--
-- Ürün Kararı:
-- - private.compute_next_due_date fonksiyonuna dokunulmaz.
-- - Yeni private.compute_month_planned_due_date yardımcısı, aktif ödemelerin
--   yalnızca next_due_date üzerinden ileriye doğru (geriye projeksiyon olmadan)
--   hedef takvim ayındaki planlanan vadesini hesaplar (Takvim modülüyle özdeş).
-- - end_date aktiflik durumundan bağımsızdır (Migration 9 kuralı korunur).
-- - public.get_workspace_dashboard mevcut tüm JSON alanlarını korur ve yalnızca
--   current_month_planned_total (text) ile current_month_planned_count (integer)
--   alanlarını ekler.
-- Hedef: PostgreSQL 15+ (lokal PG 17.12)
-- =============================================================================

-- 1. Ortak takvim ayı planlanan vade yardımcısı (private şema, PostgREST'e kapalı)
CREATE OR REPLACE FUNCTION private.compute_month_planned_due_date(
  p_anchor    date,
  p_frequency text,
  p_ref_date  date DEFAULT NULL
)
RETURNS date
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  v_ref         date := COALESCE(p_ref_date, private.today_tr());
  v_month_start date := pg_catalog.date_trunc('month', v_ref)::date;
  v_month_end   date := (v_month_start + INTERVAL '1 month - 1 day')::date;
  v_due         date;
BEGIN
  -- Migration 9 kuralı gereği end_date aktiflikten bağımsızdır;
  -- compute_next_due_date p_end_date alanını tarih kesintisi için kullanmaz.
  v_due := private.compute_next_due_date(p_anchor, p_frequency, NULL, v_month_start);

  IF v_due IS NOT NULL AND v_due <= v_month_end THEN
    RETURN v_due;
  END IF;

  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.compute_month_planned_due_date(date, text, date)
  FROM PUBLIC, anon, authenticated;

-- 2. get_workspace_dashboard: mevcut tüm alanlar korunur, yalnızca
--    current_month_planned_total ve current_month_planned_count eklenir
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
      private.compute_month_planned_due_date(rp.next_due_date, rp.frequency, v_today)
        AS month_planned_due_date,
      CASE rp.frequency
        WHEN 'monthly'     THEN rp.amount
        WHEN 'quarterly'   THEN rp.amount / 3.0
        WHEN 'semi_annual' THEN rp.amount / 6.0
        WHEN 'annual'      THEN rp.amount / 12.0
      END AS monthly_eq
    FROM public.recurring_payments rp
   WHERE rp.workspace_id = p_workspace_id
     AND rp.is_active = true
  ),
  totals AS (
    SELECT
      pg_catalog.count(*)::integer AS active_count,
      pg_catalog.round(COALESCE(pg_catalog.sum(monthly_eq), 0), 2)::text        AS monthly_total,
      pg_catalog.round(COALESCE(pg_catalog.sum(monthly_eq), 0) * 12.0, 2)::text AS yearly_total,
      pg_catalog.round(
        COALESCE(
          pg_catalog.sum(
            CASE WHEN month_planned_due_date IS NOT NULL THEN amount ELSE 0 END
          ),
          0
        ),
        2
      )::text AS current_month_planned_total,
      pg_catalog.count(month_planned_due_date)::integer AS current_month_planned_count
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
    'current_month_planned_total', (SELECT current_month_planned_total FROM totals),
    'current_month_planned_count', (SELECT current_month_planned_count FROM totals),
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
