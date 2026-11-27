-- =============================================================================
-- Migration 9: end_date Alanını Aktiflik Durumundan Ayırma ("Süresi Doldu" Kaldırma)
--
-- Ürün Kararı:
-- - end_date kolonu veritabanında korunur (geçici abonelik / deneme hatırlatması).
-- - end_date geçmiş olması ödemeyi otomatik pasif veya süresi dolmuş yapmaz.
-- - Bir ödeme yalnızca kullanıcı manuel olarak pasife aldığında (is_active = false)
--   pasif olur.
-- - Aktif ödemeler end_date geçmiş olsa bile yenileme tarihi, dashboard toplamları,
--   hane özetleri ve payment_due bildirimlerine dahil edilmeye devam eder.
-- =============================================================================

-- 1. compute_next_due_date: end_date nedeniyle NULL kesintisi yapmaz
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
  -- p_end_date imza uyumluluğu için korunur; aktif ödemenin tarih hesabını kesmez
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

  RETURN v_candidate;
END;
$$;

REVOKE ALL ON FUNCTION private.compute_next_due_date(date, text, date, date)
  FROM PUBLIC, anon, authenticated;

-- 2. get_workspace_dashboard: yalnızca is_active = true filtresi (end_date kesintisi yok)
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

-- 3. get_workspace_payments: is_expired kolonu kaldırılır
DROP FUNCTION public.get_workspace_payments(uuid);

CREATE FUNCTION public.get_workspace_payments(p_workspace_id uuid)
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
   private.compute_next_due_date(rp.next_due_date, rp.frequency, rp.end_date, v_today) ASC NULLS LAST,
   rp.name ASC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_workspace_payments(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_workspace_payments(uuid) TO authenticated;

-- 4. get_my_households: yalnızca is_active = true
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
  v_uid uuid := (SELECT auth.uid());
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
   GROUP BY rp.workspace_id
  )
  SELECT
    mh.id,
    mh.name,
    mh.owner_id,
    mh.my_role,
    COALESCE(mc.cnt, 0)              AS member_count,
    COALESCE(ps.active_cnt, 0)       AS active_payment_count,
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

-- 5. get_household_detail: yalnızca is_active = true
CREATE OR REPLACE FUNCTION public.get_household_detail(p_workspace_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid  uuid := (SELECT auth.uid());
  v_ws   public.workspaces%ROWTYPE;
  v_role text;
  v_res  jsonb;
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

-- 6. generate_due_notifications: end_date geçmiş olsa da aktif ödemeler için çalışır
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
     AND calc.eff_due IS NOT NULL
     AND v_ref BETWEEN (calc.eff_due - 3) AND calc.eff_due
     AND (rp.assigned_to IS NULL OR rp.assigned_to = wm.user_id)
     AND (p_user_id IS NULL OR wm.user_id = p_user_id)
  ON CONFLICT (user_id, payment_id, due_date, kind) DO NOTHING;
END;
$$;

REVOKE ALL ON FUNCTION private.generate_due_notifications(uuid, date)
  FROM PUBLIC, anon, authenticated;
