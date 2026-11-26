-- =============================================================================
-- Faz 3 / Migration 5: Haftalık (weekly) Ödeme Sıklığının Kaldırılması
-- Desteklenen sıklıklar: monthly, quarterly, semi_annual, annual
-- Yıllık tahmini maliyet: round(sum(monthly_eq) * 12, 2)
-- =============================================================================

-- 1. Sıklık CHECK kısıtını sıkılaştır
ALTER TABLE public.recurring_payments
  DROP CONSTRAINT recurring_payments_frequency_check;

ALTER TABLE public.recurring_payments
  ADD CONSTRAINT recurring_payments_frequency_check
  CHECK (frequency IN ('monthly', 'quarterly', 'semi_annual', 'annual'));

-- 2. Otomatik sonraki ödeme tarihi hesaplayıcısından weekly dalını kaldır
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
  IF p_end_date IS NOT NULL AND p_end_date < v_ref THEN
    RETURN NULL;
  END IF;

  IF p_anchor >= v_ref THEN
    v_candidate := p_anchor;
  ELSE
    CASE p_frequency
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

  IF p_end_date IS NOT NULL AND v_candidate > p_end_date THEN
    RETURN NULL;
  END IF;

  RETURN v_candidate;
END;
$$;

REVOKE ALL ON FUNCTION private.compute_next_due_date(date, text, date, date)
  FROM PUBLIC, anon, authenticated;

-- 3. Dashboard özeti: weekly kaldırıldı, yearly_total = round(sum(monthly_eq) * 12, 2)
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
      pg_catalog.count(*)::integer AS active_count,
      pg_catalog.round(COALESCE(pg_catalog.sum(monthly_eq), 0), 2)::text        AS monthly_total,
      pg_catalog.round(COALESCE(pg_catalog.sum(monthly_eq), 0) * 12.0, 2)::text AS yearly_total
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

-- 4. Workspace ödeme listesi: weekly dalı kaldırıldı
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
