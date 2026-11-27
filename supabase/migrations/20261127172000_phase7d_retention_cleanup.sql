-- =============================================================================
-- Faz 7D / Migration 11 (D4): Eski Kayıtların Periyodik Temizliği
--   - join_code_attempts: 30 günden eski kayıtlar silinir
--   - notifications: okunmuş (read_at IS NOT NULL) ve read_at değeri 90 günden
--     eski kayıtlar silinir; okunmamış bildirimlere dokunulmaz
--   - Mevcut tek pg_cron görevi (generate_all_notifications, p_user_id IS NULL)
--     üzerinden günlük çalışır; istemci sync_my_notifications() çağrısını etkilemez.
-- Hedef: PostgreSQL 15+ (lokal PG 17.12)
-- =============================================================================

CREATE OR REPLACE FUNCTION private.cleanup_old_records(
  p_ref_ts timestamptz DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_ref timestamptz := COALESCE(p_ref_ts, pg_catalog.now());
BEGIN
  -- 1) 30 günden eski hane katılım kodu deneme kayıtlarını temizle
  --    (Hız sınırı yalnızca son 15 dk ve son 24 saat penceresini kullanır.)
  DELETE FROM public.join_code_attempts
   WHERE attempted_at < (v_ref - INTERVAL '30 days');

  -- 2) Okunmuş ve okunmasının üzerinden 90 günden fazla geçmiş bildirimleri temizle
  --    (Okunmamış bildirimler read_at IS NULL olduğu için korunur.)
  DELETE FROM public.notifications
   WHERE read_at IS NOT NULL
     AND read_at < (v_ref - INTERVAL '90 days');
END;
$$;

REVOKE ALL ON FUNCTION private.cleanup_old_records(timestamptz)
  FROM PUBLIC, anon, authenticated;

-- Mevcut günlük pg_cron giriş noktasını genişlet:
-- p_user_id IS NULL yalnızca sistem/cron çalışmasında doğrudur;
-- istemcinin sync_my_notifications() çağrısı p_user_id = auth.uid() ile gelir
-- ve global temizlik çalıştırmaz.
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

  IF p_user_id IS NULL THEN
    PERFORM private.cleanup_old_records();
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION private.generate_all_notifications(uuid, date)
  FROM PUBLIC, anon, authenticated;
