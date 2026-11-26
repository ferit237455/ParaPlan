-- =============================================================================
-- Faz 1 / Migration 3: Row Level Security (RLS) ve Tablo/Kolon İzinleri
-- =============================================================================

-- 1. Tüm tablolarda RLS aktif
ALTER TABLE public.profiles             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workspaces           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workspace_members    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.household_join_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.join_code_attempts   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recurring_payments   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_history      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications        ENABLE ROW LEVEL SECURITY;

-- 2. Temiz tablo/sequence izin başlangıcı (derinlemesine savunma)
REVOKE ALL ON ALL TABLES    IN SCHEMA public FROM anon, authenticated;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon, authenticated;

-- 3. Okuma izinleri (satır düzeyinde RLS filtreler)
GRANT SELECT ON
  public.profiles,
  public.workspaces,
  public.workspace_members,
  public.household_join_codes,
  public.join_code_attempts,
  public.recurring_payments,
  public.payment_history,
  public.notifications
TO authenticated;

-- 4. Kolon bazlı güncelleme izinleri
GRANT UPDATE (full_name, avatar_url) ON public.profiles   TO authenticated;
GRANT UPDATE (name)                  ON public.workspaces TO authenticated;

-- 5. Ödemeler: doğrudan CRUD (RLS + trigger korumalı; workspace_id ve created_by hariç)
GRANT INSERT (
  workspace_id, assigned_to, name, category, amount, frequency,
  start_date, next_due_date, end_date, reminder_days, is_active, notes
) ON public.recurring_payments TO authenticated;

GRANT UPDATE (
  assigned_to, name, category, amount, frequency, start_date,
  next_due_date, end_date, reminder_days, is_active, notes
) ON public.recurring_payments TO authenticated;

GRANT DELETE ON public.recurring_payments TO authenticated;

-- 6. RLS Politikaları
-- profiles
CREATE POLICY p_sel ON public.profiles
  FOR SELECT TO authenticated
  USING (id = (SELECT auth.uid()) OR private.shares_workspace(id));

CREATE POLICY p_upd ON public.profiles
  FOR UPDATE TO authenticated
  USING (id = (SELECT auth.uid()))
  WITH CHECK (id = (SELECT auth.uid()));

-- workspaces (yalnızca 'name' kolonu UPDATE için grant'li)
CREATE POLICY w_sel ON public.workspaces
  FOR SELECT TO authenticated
  USING (private.is_member(id));

CREATE POLICY w_upd ON public.workspaces
  FOR UPDATE TO authenticated
  USING (private.has_role(id, ARRAY['owner', 'admin']))
  WITH CHECK (private.has_role(id, ARRAY['owner', 'admin']));

-- workspace_members (recursion yok: private.is_member RLS'yi atlar)
CREATE POLICY wm_sel ON public.workspace_members
  FOR SELECT TO authenticated
  USING (private.is_member(workspace_id));

-- household_join_codes (YALNIZCA owner görür; yazma yalnızca RPC ile)
CREATE POLICY jc_sel ON public.household_join_codes
  FOR SELECT TO authenticated
  USING (private.has_role(workspace_id, ARRAY['owner']));

-- join_code_attempts (yalnızca kendi denemeleri)
CREATE POLICY jca_sel ON public.join_code_attempts
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()));

-- recurring_payments
CREATE POLICY rp_sel ON public.recurring_payments
  FOR SELECT TO authenticated
  USING (private.is_member(workspace_id));

CREATE POLICY rp_ins ON public.recurring_payments
  FOR INSERT TO authenticated
  WITH CHECK (
    private.is_member(workspace_id)
    AND created_by = (SELECT auth.uid())
  );

CREATE POLICY rp_upd ON public.recurring_payments
  FOR UPDATE TO authenticated
  USING (
    private.is_member(workspace_id)
    AND (
      created_by = (SELECT auth.uid())
      OR private.has_role(workspace_id, ARRAY['owner', 'admin'])
    )
  )
  WITH CHECK (
    private.is_member(workspace_id)
    AND (
      created_by = (SELECT auth.uid())
      OR private.has_role(workspace_id, ARRAY['owner', 'admin'])
    )
  );

CREATE POLICY rp_del ON public.recurring_payments
  FOR DELETE TO authenticated
  USING (
    private.is_member(workspace_id)
    AND (
      created_by = (SELECT auth.uid())
      OR private.has_role(workspace_id, ARRAY['owner', 'admin'])
    )
  );

-- payment_history (yazma yalnızca RPC ile)
CREATE POLICY ph_sel ON public.payment_history
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
        FROM public.recurring_payments r
       WHERE r.id = public.payment_history.payment_id
         AND private.is_member(r.workspace_id)
    )
  );

-- notifications (yazma yalnızca RPC ile; güncel üyelik şart)
CREATE POLICY n_sel ON public.notifications
  FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    AND private.is_member(workspace_id)
  );
