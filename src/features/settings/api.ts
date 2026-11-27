import { supabase } from '@/lib/supabase'

export interface UserProfile {
  id: string
  full_name: string | null
  created_at: string
  updated_at: string
}

function getClient() {
  if (!supabase) {
    throw new Error('Supabase bağlantısı yapılandırılmamış.')
  }
  return supabase
}

function mapPasswordError(message: string, phase: 'verify' | 'update'): string {
  const lower = message.toLowerCase()
  if (lower.includes('invalid login credentials')) {
    return 'Mevcut şifreniz hatalı.'
  }
  if (lower.includes('different from the old password')) {
    return 'Yeni şifre mevcut şifreyle aynı olamaz.'
  }
  if (lower.includes('password should be at least')) {
    return 'Yeni şifre en az 6 karakter olmalıdır.'
  }
  if (lower.includes('rate limit') || lower.includes('too many requests')) {
    return 'Çok fazla deneme yapıldı. Lütfen biraz bekleyip tekrar deneyin.'
  }
  return phase === 'verify'
    ? 'Mevcut şifre doğrulanamadı. Lütfen tekrar deneyin.'
    : 'Şifre güncellenirken bir hata oluştu. Lütfen tekrar deneyin.'
}

export async function fetchMyProfile(userId: string): Promise<UserProfile> {
  const client = getClient()
  const { data, error } = await client
    .from('profiles')
    .select('id, full_name, created_at, updated_at')
    .eq('id', userId)
    .single()
  if (error) throw error
  return data
}

/**
 * profiles.full_name tek doğruluk kaynağıdır (Auth metadata senkronizasyonu yapılmaz).
 * RLS (p_upd: id = auth.uid()) ve kolon bazlı GRANT UPDATE(full_name, avatar_url) korur.
 */
export async function updateMyProfileName(
  userId: string,
  fullName: string,
): Promise<UserProfile> {
  const client = getClient()
  const trimmed = fullName.trim()
  const { data, error } = await client
    .from('profiles')
    .update({ full_name: trimmed })
    .eq('id', userId)
    .select('id, full_name, created_at, updated_at')
    .single()
  if (error) throw error
  return data
}

/**
 * Önce mevcut şifre Supabase Auth ile doğrulanır; doğrulama başarısızsa
 * şifre güncelleme çağrısı yapılmaz.
 */
export async function changeMyPassword(
  email: string,
  currentPassword: string,
  newPassword: string,
): Promise<void> {
  const client = getClient()

  const { error: verifyError } = await client.auth.signInWithPassword({
    email: email.trim(),
    password: currentPassword,
  })
  if (verifyError) {
    throw new Error(mapPasswordError(verifyError.message, 'verify'))
  }

  const { error: updateError } = await client.auth.updateUser({
    password: newPassword,
  })
  if (updateError) {
    throw new Error(mapPasswordError(updateError.message, 'update'))
  }
}
