-- =============================================================================
-- Faz 1 / Migration 1: Eklentiler, Şemalar, Varsayılan İzinler ve Tablolar
-- Hedef: PostgreSQL 15+ (lokal PG 17.12)
-- =============================================================================

-- 1. Gerekli eklentiler
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- 2. Private şema (PostgREST exposed schemas listesine EKLENMEZ)
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon;
GRANT USAGE ON SCHEMA private TO authenticated;

-- 3. Varsayılan izin sertleştirmesi (yeni objeler kapalı başlar)
ALTER DEFAULT PRIVILEGES FOR ROLE postgres
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON SEQUENCES FROM anon, authenticated;

-- 4. profiles (currency kolonu yok — uygulama yalnızca TRY destekler)
CREATE TABLE public.profiles (
  id          uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name   text CHECK (full_name IS NULL OR char_length(full_name) <= 100),
  avatar_url  text CHECK (
                avatar_url IS NULL
                OR (avatar_url ~ '^https://' AND char_length(avatar_url) <= 2048)
              ),
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now()
);

-- 5. workspaces (kişisel + isteğe bağlı hane)
CREATE TABLE public.workspaces (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name        text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 60),
  type        text NOT NULL CHECK (type IN ('personal', 'household')),
  owner_id    uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX one_personal_per_user
  ON public.workspaces (owner_id)
  WHERE type = 'personal';

CREATE INDEX ws_owner_idx
  ON public.workspaces (owner_id);

-- 6. workspace_members (composite PK = assigned_to composite FK hedefi)
CREATE TABLE public.workspace_members (
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  user_id      uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role         text NOT NULL DEFAULT 'member' CHECK (role IN ('owner', 'admin', 'member')),
  joined_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (workspace_id, user_id)
);

CREATE UNIQUE INDEX one_owner_per_workspace
  ON public.workspace_members (workspace_id)
  WHERE role = 'owner';

CREATE INDEX wm_user_idx
  ON public.workspace_members (user_id);

-- 7. household_join_codes (12 karakter, tiresiz normalize, süresiz, tek aktif kod)
CREATE TABLE public.household_join_codes (
  id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id   uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  code           text NOT NULL UNIQUE
                 CHECK (code ~ '^[A-HJKMNP-Z2-9]{12}$'),
  is_active      boolean NOT NULL DEFAULT true,
  created_by     uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at     timestamptz NOT NULL DEFAULT now(),
  deactivated_at timestamptz
);

CREATE UNIQUE INDEX one_active_code_per_household
  ON public.household_join_codes (workspace_id)
  WHERE is_active;

CREATE INDEX hjc_ws_idx
  ON public.household_join_codes (workspace_id);

-- 8. join_code_attempts (denenen kod hiçbir biçimde saklanmaz)
CREATE TABLE public.join_code_attempts (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id      uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  success      boolean NOT NULL,
  attempted_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX jca_user_time_idx
  ON public.join_code_attempts (user_id, attempted_at DESC);

-- 9. recurring_payments (yalnızca TRY, numeric(12,2), assigned_to composite FK)
CREATE TABLE public.recurring_payments (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id  uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  created_by    uuid DEFAULT auth.uid() REFERENCES public.profiles(id) ON DELETE SET NULL,
  assigned_to   uuid,
  name          text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 1 AND 80),
  category      text NOT NULL CHECK (category IN (
                  'streaming', 'utilities', 'insurance', 'rent', 'subscription',
                  'education', 'health', 'transport', 'other'
                )),
  amount        numeric(12, 2) NOT NULL CHECK (amount > 0),
  frequency     text NOT NULL CHECK (frequency IN (
                  'weekly', 'monthly', 'quarterly', 'semi_annual', 'annual'
                )),
  start_date    date NOT NULL DEFAULT CURRENT_DATE,
  next_due_date date NOT NULL,
  end_date      date CHECK (end_date IS NULL OR end_date >= start_date),
  reminder_days smallint NOT NULL DEFAULT 3 CHECK (reminder_days BETWEEN 0 AND 30),
  is_active     boolean NOT NULL DEFAULT true,
  notes         text CHECK (notes IS NULL OR char_length(notes) <= 500),
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),

  CONSTRAINT rp_assigned_member_fk
    FOREIGN KEY (workspace_id, assigned_to)
    REFERENCES public.workspace_members (workspace_id, user_id)
    ON DELETE SET NULL (assigned_to)
);

CREATE INDEX rp_ws_due_idx
  ON public.recurring_payments (workspace_id, next_due_date)
  WHERE is_active;

-- 10. payment_history (yazma yalnızca RPC ile)
CREATE TABLE public.payment_history (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  payment_id   uuid NOT NULL REFERENCES public.recurring_payments(id) ON DELETE CASCADE,
  recorded_by  uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  amount       numeric(12, 2) NOT NULL CHECK (amount >= 0),
  due_date     date NOT NULL,
  status       text NOT NULL CHECK (status IN ('paid', 'skipped')),
  recorded_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE (payment_id, due_date)
);

-- 11. notifications (yalnızca uygulama içi bildirim merkezi)
CREATE TABLE public.notifications (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  workspace_id uuid NOT NULL REFERENCES public.workspaces(id) ON DELETE CASCADE,
  payment_id   uuid NOT NULL REFERENCES public.recurring_payments(id) ON DELETE CASCADE,
  kind         text NOT NULL CHECK (kind IN ('payment_due', 'payment_overdue')),
  due_date     date NOT NULL,
  read_at      timestamptz,
  created_at   timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, payment_id, due_date, kind)
);

CREATE INDEX notif_user_unread_idx
  ON public.notifications (user_id, created_at DESC)
  WHERE read_at IS NULL;

CREATE INDEX notif_payment_idx
  ON public.notifications (payment_id);

CREATE INDEX notif_user_ws_idx
  ON public.notifications (user_id, workspace_id);
