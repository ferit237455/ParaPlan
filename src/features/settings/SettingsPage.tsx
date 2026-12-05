import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router'
import { useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { KeyRound, LogOut, Mail, Moon, Palette, Sun, User } from 'lucide-react'
import { Button } from '@/components/ui/button'
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { useAuth } from '@/features/auth/authContext'
import { formatDateTR } from '@/features/payments/constants'
import { applyTheme, getStoredTheme, type ThemeMode } from '@/lib/theme'
import { cn } from '@/lib/utils'
import {
  changePasswordSchema,
  profileNameSchema,
  type ChangePasswordFormValues,
  type ProfileNameFormValues,
} from './schemas'
import {
  useChangePassword,
  useMyProfile,
  useUpdateProfileName,
} from './useSettings'

export function SettingsPage() {
  const navigate = useNavigate()
  const { user, signOut } = useAuth()
  const userId = user?.id
  const userEmail = user?.email ?? ''

  const {
    data: profile,
    isLoading: profileLoading,
    error: profileError,
  } = useMyProfile(userId)
  const updateProfileName = useUpdateProfileName(userId)
  const changePassword = useChangePassword()

  const [profileStatus, setProfileStatus] = useState<{
    type: 'success' | 'error'
    message: string
  } | null>(null)
  const [passwordStatus, setPasswordStatus] = useState<{
    type: 'success' | 'error'
    message: string
  } | null>(null)
  const [signingOut, setSigningOut] = useState(false)
  const [theme, setTheme] = useState<ThemeMode>(() => getStoredTheme())

  const handleSelectTheme = (nextTheme: ThemeMode) => {
    setTheme(nextTheme)
    applyTheme(nextTheme)
  }

  const profileForm = useForm<ProfileNameFormValues>({
    resolver: zodResolver(profileNameSchema),
    defaultValues: {
      fullName: '',
    },
  })

  const passwordForm = useForm<ChangePasswordFormValues>({
    resolver: zodResolver(changePasswordSchema),
    defaultValues: {
      currentPassword: '',
      newPassword: '',
      confirmPassword: '',
    },
  })

  useEffect(() => {
    if (profile) {
      profileForm.reset({ fullName: profile.full_name ?? '' })
    }
  }, [profile, profileForm])

  const watchedFullName = profileForm.watch('fullName')
  const currentStoredName = (profile?.full_name ?? '').trim()
  const isNameUnchanged = watchedFullName.trim() === currentStoredName

  const handleProfileSubmit = async (values: ProfileNameFormValues) => {
    setProfileStatus(null)
    try {
      const updated = await updateProfileName.mutateAsync(values.fullName)
      profileForm.reset({ fullName: updated.full_name ?? '' })
      setProfileStatus({
        type: 'success',
        message: 'Profil adınız başarıyla güncellendi.',
      })
    } catch {
      setProfileStatus({
        type: 'error',
        message: 'Profil adı güncellenirken bir hata oluştu. Lütfen tekrar deneyin.',
      })
    }
  }

  const handlePasswordSubmit = async (values: ChangePasswordFormValues) => {
    setPasswordStatus(null)
    if (!userEmail) {
      setPasswordStatus({
        type: 'error',
        message: 'Hesap e-posta bilgisi bulunamadı.',
      })
      return
    }

    try {
      await changePassword.mutateAsync({
        email: userEmail,
        currentPassword: values.currentPassword,
        newPassword: values.newPassword,
      })
      passwordForm.reset({
        currentPassword: '',
        newPassword: '',
        confirmPassword: '',
      })
      setPasswordStatus({
        type: 'success',
        message: 'Şifreniz başarıyla güncellendi.',
      })
    } catch (err) {
      setPasswordStatus({
        type: 'error',
        message:
          err instanceof Error
            ? err.message
            : 'Şifre güncellenirken bir hata oluştu. Lütfen tekrar deneyin.',
      })
    }
  }

  const handleSignOut = async () => {
    setSigningOut(true)
    await signOut()
    navigate('/auth/login', { replace: true })
  }

  return (
    <section className="mx-auto max-w-2xl space-y-6">
      <div className="space-y-1">
        <h1 className="text-2xl font-semibold tracking-tight text-foreground">
          Ayarlar
        </h1>
        <p className="text-sm text-muted-foreground">
          Profil bilgilerinizi ve hesap güvenliğinizi yönetin.
        </p>
      </div>

      {/* 1. Profil Bilgileri */}
      <Card>
        <CardHeader>
          <div className="flex items-center gap-2">
            <User className="size-4 text-primary" />
            <CardTitle className="text-base sm:text-lg">
              Profil Bilgileri
            </CardTitle>
          </div>
          <CardDescription>
            Hane üye listelerinde ve ödeme sorumluluklarında görünen adınız.
          </CardDescription>
        </CardHeader>
        <CardContent>
          {profileLoading ? (
            <p className="text-sm text-muted-foreground">
              Profil bilgileri yükleniyor…
            </p>
          ) : profileError ? (
            <div
              role="alert"
              className="rounded-xl border border-destructive/25 bg-destructive/8 px-3.5 py-2.5 text-sm text-destructive"
            >
              Profil bilgileri yüklenemedi. Lütfen sayfayı yenileyin.
            </div>
          ) : (
            <form
              onSubmit={profileForm.handleSubmit(handleProfileSubmit)}
              noValidate
              className="space-y-4"
            >
              {profileStatus && (
                <div
                  role={profileStatus.type === 'error' ? 'alert' : 'status'}
                  className={
                    profileStatus.type === 'error'
                      ? 'rounded-xl border border-destructive/25 bg-destructive/8 px-3.5 py-2.5 text-sm text-destructive'
                      : 'rounded-xl border border-primary/25 bg-accent/40 px-3.5 py-2.5 text-sm text-foreground'
                  }
                >
                  {profileStatus.message}
                </div>
              )}

              <div className="space-y-1.5">
                <Label htmlFor="settings-full-name">Ad Soyad</Label>
                <Input
                  id="settings-full-name"
                  maxLength={100}
                  autoComplete="name"
                  aria-invalid={Boolean(profileForm.formState.errors.fullName)}
                  {...profileForm.register('fullName', {
                    onChange: () => {
                      if (profileStatus) setProfileStatus(null)
                    },
                  })}
                />
                {profileForm.formState.errors.fullName && (
                  <p className="text-xs text-destructive">
                    {profileForm.formState.errors.fullName.message}
                  </p>
                )}
              </div>

              <div className="flex justify-end">
                <Button
                  type="submit"
                  disabled={updateProfileName.isPending || isNameUnchanged}
                  className="w-full sm:w-auto"
                >
                  {updateProfileName.isPending ? 'Kaydediliyor…' : 'Kaydet'}
                </Button>
              </div>
            </form>
          )}
        </CardContent>
      </Card>

      {/* 2. Hesap Bilgileri (Salt Okunur) */}
      <Card>
        <CardHeader>
          <div className="flex items-center gap-2">
            <Mail className="size-4 text-primary" />
            <CardTitle className="text-base sm:text-lg">
              Hesap Bilgileri
            </CardTitle>
          </div>
          <CardDescription>
            Oturum açma e-posta adresiniz ve üyelik bilgileriniz.
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          <div className="space-y-1.5">
            <Label htmlFor="settings-email">E-posta Adresi</Label>
            <Input
              id="settings-email"
              type="email"
              value={userEmail}
              readOnly
              disabled
              className="bg-secondary/50 opacity-100"
            />
            <p className="text-xs text-muted-foreground">
              E-posta adresi bu sürümde yalnızca görüntülenebilir.
            </p>
          </div>

          {profile?.created_at && (
            <div className="flex items-center justify-between gap-3 rounded-xl border border-border bg-secondary/45 px-4 py-3 text-sm">
              <span className="text-muted-foreground">Üyelik Tarihi</span>
              <span className="font-medium text-foreground">
                {formatDateTR(profile.created_at.slice(0, 10))}
              </span>
            </div>
          )}
        </CardContent>
      </Card>

      {/* 3. Görünüm (Açık / Koyu / Lila Tema) */}
      <Card>
        <CardHeader>
          <div className="flex items-center gap-2">
            {theme === 'dark' ? (
              <Moon className="size-4 text-primary" />
            ) : theme === 'lilac' ? (
              <Palette className="size-4 text-primary" />
            ) : (
              <Sun className="size-4 text-primary" />
            )}
            <CardTitle className="text-base sm:text-lg">Görünüm</CardTitle>
          </div>
          <CardDescription>
            Uygulamanın açık, koyu veya lila tema görünümünü seçin.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <div
            role="radiogroup"
            aria-label="Tema seçimi"
            className="grid grid-cols-1 gap-3 sm:grid-cols-3"
          >
            {(
              [
                {
                  value: 'light',
                  label: 'Açık Tema',
                  description: 'Yeşil ve krem ferah görünüm',
                  icon: Sun,
                  testId: 'theme-light',
                  swatches: ['#faf8f4', '#14532d', '#e4f0e8'],
                },
                {
                  value: 'dark',
                  label: 'Koyu Tema',
                  description: 'Koyu yeşil-antrasit görünüm',
                  icon: Moon,
                  testId: 'theme-dark',
                  swatches: ['#101914', '#4ade80', '#213128'],
                },
                {
                  value: 'lilac',
                  label: 'Lila Tema',
                  description: 'Sakin lavanta ve mor görünüm',
                  icon: Palette,
                  testId: 'theme-lilac',
                  swatches: ['#f5f0fa', '#7653a6', '#e9ddf5'],
                },
              ] as const
            ).map((opt) => {
              const Icon = opt.icon
              const isSelected = theme === opt.value
              return (
                <button
                  key={opt.value}
                  type="button"
                  role="radio"
                  aria-checked={isSelected}
                  data-testid={opt.testId}
                  onClick={() => handleSelectTheme(opt.value)}
                  className={cn(
                    'flex min-h-20 flex-col justify-between gap-3 rounded-xl border p-3.5 text-left transition-colors cursor-pointer focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring',
                    isSelected
                      ? 'border-primary bg-accent/55 text-foreground'
                      : 'border-border bg-background/60 text-muted-foreground hover:border-primary/40 hover:bg-secondary/60 hover:text-foreground',
                  )}
                >
                  <div className="flex items-center justify-between gap-2">
                    <span
                      className={cn(
                        'flex size-9 shrink-0 items-center justify-center rounded-xl',
                        isSelected
                          ? 'bg-primary text-primary-foreground'
                          : 'bg-secondary text-secondary-foreground',
                      )}
                    >
                      <Icon className="size-4" />
                    </span>
                    <span
                      aria-hidden="true"
                      className="flex items-center gap-1"
                    >
                      {opt.swatches.map((hex) => (
                        <span
                          key={hex}
                          className="size-3.5 rounded-full border border-border/80"
                          style={{ backgroundColor: hex }}
                        />
                      ))}
                    </span>
                  </div>
                  <div className="min-w-0">
                    <p className="text-sm font-semibold text-foreground">
                      {opt.label}
                    </p>
                    <p className="text-xs text-muted-foreground">
                      {opt.description}
                    </p>
                  </div>
                </button>
              )
            })}
          </div>
        </CardContent>
      </Card>

      {/* 4. Şifre Değiştir */}
      <Card>
        <CardHeader>
          <div className="flex items-center gap-2">
            <KeyRound className="size-4 text-primary" />
            <CardTitle className="text-base sm:text-lg">
              Şifre Değiştir
            </CardTitle>
          </div>
          <CardDescription>
            Güvenliğiniz için önce mevcut şifrenizi doğrulayın.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <form
            onSubmit={passwordForm.handleSubmit(handlePasswordSubmit)}
            noValidate
            className="space-y-4"
          >
            {passwordStatus && (
              <div
                role={passwordStatus.type === 'error' ? 'alert' : 'status'}
                className={
                  passwordStatus.type === 'error'
                    ? 'rounded-xl border border-destructive/25 bg-destructive/8 px-3.5 py-2.5 text-sm text-destructive'
                    : 'rounded-xl border border-primary/25 bg-accent/40 px-3.5 py-2.5 text-sm text-foreground'
                }
              >
                {passwordStatus.message}
              </div>
            )}

            <div className="space-y-1.5">
              <Label htmlFor="settings-current-password">Mevcut Şifre</Label>
              <Input
                id="settings-current-password"
                type="password"
                autoComplete="current-password"
                aria-invalid={Boolean(
                  passwordForm.formState.errors.currentPassword,
                )}
                {...passwordForm.register('currentPassword')}
              />
              {passwordForm.formState.errors.currentPassword && (
                <p className="text-xs text-destructive">
                  {passwordForm.formState.errors.currentPassword.message}
                </p>
              )}
            </div>

            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
              <div className="space-y-1.5">
                <Label htmlFor="settings-new-password">Yeni Şifre</Label>
                <Input
                  id="settings-new-password"
                  type="password"
                  autoComplete="new-password"
                  aria-invalid={Boolean(
                    passwordForm.formState.errors.newPassword,
                  )}
                  {...passwordForm.register('newPassword')}
                />
                {passwordForm.formState.errors.newPassword && (
                  <p className="text-xs text-destructive">
                    {passwordForm.formState.errors.newPassword.message}
                  </p>
                )}
              </div>

              <div className="space-y-1.5">
                <Label htmlFor="settings-confirm-password">
                  Yeni Şifre (Tekrar)
                </Label>
                <Input
                  id="settings-confirm-password"
                  type="password"
                  autoComplete="new-password"
                  aria-invalid={Boolean(
                    passwordForm.formState.errors.confirmPassword,
                  )}
                  {...passwordForm.register('confirmPassword')}
                />
                {passwordForm.formState.errors.confirmPassword && (
                  <p className="text-xs text-destructive">
                    {passwordForm.formState.errors.confirmPassword.message}
                  </p>
                )}
              </div>
            </div>

            <p className="text-xs text-muted-foreground">
              Yeni şifreniz en az 6 karakter olmalı ve mevcut şifrenizden farklı
              olmalıdır.
            </p>

            <div className="flex justify-end">
              <Button
                type="submit"
                disabled={changePassword.isPending}
                className="w-full sm:w-auto"
              >
                {changePassword.isPending
                  ? 'Güncelleniyor…'
                  : 'Şifreyi Güncelle'}
              </Button>
            </div>
          </form>
        </CardContent>
      </Card>

      {/* 4. Oturum / Çıkış Yap */}
      <Card>
        <CardHeader>
          <CardTitle className="text-base sm:text-lg">Oturum</CardTitle>
          <CardDescription>
            Bu cihazdaki oturumunuzu güvenli biçimde sonlandırabilirsiniz.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <Button
            type="button"
            variant="outline"
            disabled={signingOut}
            onClick={handleSignOut}
            className="w-full text-destructive hover:text-destructive sm:w-auto"
          >
            <LogOut className="size-4" />
            {signingOut ? 'Çıkış yapılıyor…' : 'Çıkış Yap'}
          </Button>
        </CardContent>
      </Card>
    </section>
  )
}
