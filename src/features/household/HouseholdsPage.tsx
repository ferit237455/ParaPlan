import { useState } from 'react'
import { Link, useNavigate } from 'react-router'
import { useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import {
  ChevronRight,
  CreditCard,
  Home,
  KeyRound,
  Plus,
  Users,
  X,
} from 'lucide-react'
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
import { formatJoinCode } from '@/lib/joinCode'
import { formatTRY } from '@/lib/money'
import {
  householdNameSchema,
  joinCodeSchema,
  ROLE_LABELS,
  type HouseholdNameFormValues,
  type JoinCodeFormValues,
} from './schemas'
import {
  useCreateHousehold,
  useJoinHouseholdByCode,
  useMyHouseholds,
} from './useHouseholds'

type ActivePanel = 'none' | 'create' | 'join'

export function HouseholdsPage() {
  const { user } = useAuth()
  const navigate = useNavigate()
  const {
    data: households = [],
    isLoading,
    error,
  } = useMyHouseholds(Boolean(user))
  const createMutation = useCreateHousehold()
  const joinMutation = useJoinHouseholdByCode()

  const [panel, setPanel] = useState<ActivePanel>('none')
  const [createError, setCreateError] = useState<string | null>(null)
  const [joinFeedback, setJoinFeedback] = useState<{
    type: 'error' | 'info'
    message: string
    workspaceId?: string
  } | null>(null)

  const createForm = useForm<HouseholdNameFormValues>({
    resolver: zodResolver(householdNameSchema),
    defaultValues: { name: '' },
  })

  const joinForm = useForm<JoinCodeFormValues>({
    resolver: zodResolver(joinCodeSchema),
    defaultValues: { code: '' },
  })

  const handleOpenPanel = (next: ActivePanel) => {
    setCreateError(null)
    setJoinFeedback(null)
    setPanel((prev) => (prev === next ? 'none' : next))
  }

  const handleCreateSubmit = async (values: HouseholdNameFormValues) => {
    setCreateError(null)
    try {
      const result = await createMutation.mutateAsync(values.name)
      createForm.reset()
      setPanel('none')
      navigate(`/household/${result.workspace_id}`)
    } catch (err) {
      const msg =
        err instanceof Error && err.message.includes('10')
          ? 'En fazla 10 hanenin sahibi olabilirsiniz.'
          : 'Hane oluşturulurken bir hata oluştu. Lütfen tekrar deneyin.'
      setCreateError(msg)
    }
  }

  const handleJoinSubmit = async (values: JoinCodeFormValues) => {
    setJoinFeedback(null)
    try {
      const result = await joinMutation.mutateAsync(values.code)
      if (result.status === 'joined' && result.workspace_id) {
        joinForm.reset()
        setPanel('none')
        navigate(`/household/${result.workspace_id}`)
        return
      }
      if (result.status === 'already_member') {
        setJoinFeedback({
          type: 'info',
          message: `"${result.workspace_name ?? 'Bu hane'}" hanesinin zaten üyesisiniz.`,
          workspaceId: result.workspace_id,
        })
        return
      }
      if (result.status === 'rate_limited') {
        setJoinFeedback({
          type: 'error',
          message:
            'Çok fazla hatalı deneme yaptınız. Lütfen 15 dakika sonra tekrar deneyin.',
        })
        return
      }
      if (result.status === 'household_full') {
        setJoinFeedback({
          type: 'error',
          message:
            'Bu hane 20 üye sınırına ulaştığı için yeni katılım yapılamıyor.',
        })
        return
      }
      setJoinFeedback({
        type: 'error',
        message: 'Katılım kodu geçersiz veya artık aktif değil.',
      })
    } catch {
      setJoinFeedback({
        type: 'error',
        message: 'Katılım işlemi sırasında bir hata oluştu. Lütfen tekrar deneyin.',
      })
    }
  }

  return (
    <section className="space-y-6">
      {/* Başlık ve ana aksiyonlar */}
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div className="space-y-1">
          <h1 className="text-2xl font-semibold tracking-tight text-foreground">
            Hanelerim
          </h1>
          <p className="text-sm text-muted-foreground">
            Ortak ev ve aile giderlerini kişisel alanınızdan ayrı olarak takip
            edin.
          </p>
        </div>

        <div className="flex flex-col gap-2 sm:flex-row">
          <Button
            type="button"
            variant={panel === 'join' ? 'secondary' : 'outline'}
            onClick={() => handleOpenPanel('join')}
            className="w-full sm:w-auto"
          >
            <KeyRound className="size-4" />
            Kodla Katıl
          </Button>
          <Button
            type="button"
            onClick={() => handleOpenPanel('create')}
            className="w-full sm:w-auto"
          >
            <Plus className="size-4" />
            Yeni Hane Oluştur
          </Button>
        </div>
      </div>

      {/* Yeni Hane Oluştur paneli */}
      {panel === 'create' && (
        <Card className="border-primary/30">
          <CardHeader className="flex flex-row items-start justify-between gap-3">
            <div className="space-y-1">
              <CardTitle className="text-base sm:text-lg">
                Yeni Hane Oluştur
              </CardTitle>
              <CardDescription>
                Hane oluşturulduğunda size özel 12 karakterli bir katılım kodu
                üretilir.
              </CardDescription>
            </div>
            <Button
              type="button"
              variant="ghost"
              size="icon"
              aria-label="Formu kapat"
              onClick={() => setPanel('none')}
            >
              <X className="size-4" />
            </Button>
          </CardHeader>
          <CardContent>
            <form
              onSubmit={createForm.handleSubmit(handleCreateSubmit)}
              noValidate
              className="space-y-4"
            >
              {createError && (
                <div
                  role="alert"
                  className="rounded-xl border border-destructive/25 bg-destructive/8 px-3.5 py-2.5 text-sm text-destructive"
                >
                  {createError}
                </div>
              )}

              <div className="space-y-1.5">
                <Label htmlFor="new-household-name">Hane Adı</Label>
                <Input
                  id="new-household-name"
                  placeholder="Örn. Aile Evi, Öğrenci Evi"
                  maxLength={60}
                  aria-invalid={Boolean(createForm.formState.errors.name)}
                  {...createForm.register('name')}
                />
                {createForm.formState.errors.name && (
                  <p className="text-xs text-destructive">
                    {createForm.formState.errors.name.message}
                  </p>
                )}
              </div>

              <div className="flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
                <Button
                  type="button"
                  variant="outline"
                  disabled={createMutation.isPending}
                  onClick={() => setPanel('none')}
                  className="w-full sm:w-auto"
                >
                  İptal
                </Button>
                <Button
                  type="submit"
                  disabled={createMutation.isPending}
                  className="w-full sm:w-auto"
                >
                  {createMutation.isPending ? 'Oluşturuluyor…' : 'Haneyi Oluştur'}
                </Button>
              </div>
            </form>
          </CardContent>
        </Card>
      )}

      {/* Katılım Koduyla Katıl paneli */}
      {panel === 'join' && (
        <Card className="border-primary/30">
          <CardHeader className="flex flex-row items-start justify-between gap-3">
            <div className="space-y-1">
              <CardTitle className="text-base sm:text-lg">
                Katılım Koduyla Haneye Katıl
              </CardTitle>
              <CardDescription>
                Hane sahibinden aldığınız 12 karakterli kodu girin.
              </CardDescription>
            </div>
            <Button
              type="button"
              variant="ghost"
              size="icon"
              aria-label="Formu kapat"
              onClick={() => setPanel('none')}
            >
              <X className="size-4" />
            </Button>
          </CardHeader>
          <CardContent>
            <form
              onSubmit={joinForm.handleSubmit(handleJoinSubmit)}
              noValidate
              className="space-y-4"
            >
              {joinFeedback && (
                <div
                  role={joinFeedback.type === 'error' ? 'alert' : 'status'}
                  className={
                    joinFeedback.type === 'error'
                      ? 'rounded-xl border border-destructive/25 bg-destructive/8 px-3.5 py-2.5 text-sm text-destructive'
                      : 'flex flex-wrap items-center justify-between gap-2 rounded-xl border border-primary/25 bg-accent/40 px-3.5 py-2.5 text-sm text-foreground'
                  }
                >
                  <span>{joinFeedback.message}</span>
                  {joinFeedback.workspaceId && (
                    <Link
                      to={`/household/${joinFeedback.workspaceId}`}
                      className="font-medium text-primary underline underline-offset-4"
                    >
                      Haneye Git
                    </Link>
                  )}
                </div>
              )}

              <div className="space-y-1.5">
                <Label htmlFor="join-household-code">Katılım Kodu</Label>
                <Input
                  id="join-household-code"
                  placeholder="XXXX-XXXX-XXXX"
                  maxLength={14}
                  autoCapitalize="characters"
                  autoComplete="off"
                  spellCheck={false}
                  className="font-mono tracking-wider uppercase"
                  aria-invalid={Boolean(joinForm.formState.errors.code)}
                  {...joinForm.register('code', {
                    onChange: (e) => {
                      const formatted = formatJoinCode(e.target.value)
                      joinForm.setValue('code', formatted, {
                        shouldValidate: false,
                      })
                    },
                  })}
                />
                {joinForm.formState.errors.code && (
                  <p className="text-xs text-destructive">
                    {joinForm.formState.errors.code.message}
                  </p>
                )}
              </div>

              <div className="flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
                <Button
                  type="button"
                  variant="outline"
                  disabled={joinMutation.isPending}
                  onClick={() => setPanel('none')}
                  className="w-full sm:w-auto"
                >
                  İptal
                </Button>
                <Button
                  type="submit"
                  disabled={joinMutation.isPending}
                  className="w-full sm:w-auto"
                >
                  {joinMutation.isPending ? 'Katılınıyor…' : 'Haneye Katıl'}
                </Button>
              </div>
            </form>
          </CardContent>
        </Card>
      )}

      {/* Hane listesi */}
      {isLoading && (
        <Card>
          <CardContent className="py-10 text-center text-sm text-muted-foreground">
            Haneleriniz yükleniyor…
          </CardContent>
        </Card>
      )}

      {error && (
        <div
          role="alert"
          className="rounded-xl border border-destructive/25 bg-destructive/8 p-4 text-sm text-destructive"
        >
          Haneler yüklenirken bir hata oluştu. Lütfen sayfayı yenileyin.
        </div>
      )}

      {!isLoading && !error && households.length === 0 && (
        <Card>
          <CardContent className="flex flex-col items-center gap-4 py-12 text-center">
            <div className="flex size-12 items-center justify-center rounded-2xl bg-secondary text-primary">
              <Home className="size-6" />
            </div>
            <div className="max-w-md space-y-1">
              <p className="text-base font-medium text-foreground">
                Henüz bir haneye üye değilsiniz
              </p>
              <p className="text-sm text-muted-foreground">
                Hane kullanımı isteğe bağlıdır. Ortak fatura ve abonelikleri
                birlikte takip etmek için yeni bir hane oluşturabilir veya
                katılım koduyla mevcut bir haneye katılabilirsiniz.
              </p>
            </div>
            <div className="flex w-full flex-col gap-2 sm:w-auto sm:flex-row">
              <Button
                type="button"
                variant="outline"
                onClick={() => handleOpenPanel('join')}
                className="w-full sm:w-auto"
              >
                <KeyRound className="size-4" />
                Kodla Katıl
              </Button>
              <Button
                type="button"
                onClick={() => handleOpenPanel('create')}
                className="w-full sm:w-auto"
              >
                <Plus className="size-4" />
                Yeni Hane Oluştur
              </Button>
            </div>
          </CardContent>
        </Card>
      )}

      {!isLoading && !error && households.length > 0 && (
        <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
          {households.map((item) => (
            <Link
              key={item.id}
              to={`/household/${item.id}`}
              className="group block rounded-2xl focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
            >
              <Card className="h-full transition-colors group-hover:border-primary/40">
                <CardContent className="flex h-full flex-col justify-between gap-4 p-5">
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0 space-y-1.5">
                      <div className="flex flex-wrap items-center gap-2">
                        <span className="inline-flex items-center gap-1 rounded-full bg-accent px-2.5 py-0.5 text-[11px] font-medium text-accent-foreground">
                          <Home className="size-3" />
                          Ortak Hane
                        </span>
                        <span className="rounded-full bg-secondary px-2.5 py-0.5 text-[11px] font-medium text-secondary-foreground">
                          {ROLE_LABELS[item.my_role]}
                        </span>
                      </div>
                      <h2 className="truncate text-lg font-semibold text-foreground">
                        {item.name}
                      </h2>
                    </div>

                    <span className="flex size-9 shrink-0 items-center justify-center rounded-xl bg-secondary text-muted-foreground transition-colors group-hover:bg-primary group-hover:text-primary-foreground">
                      <ChevronRight className="size-4" />
                    </span>
                  </div>

                  <div className="flex flex-wrap items-end justify-between gap-3 border-t border-border pt-3.5">
                    <div className="flex flex-wrap items-center gap-3 text-xs text-muted-foreground sm:text-sm">
                      <span className="inline-flex items-center gap-1.5">
                        <Users className="size-4 shrink-0" />
                        {item.member_count} üye
                      </span>
                      <span className="inline-flex items-center gap-1.5">
                        <CreditCard className="size-4 shrink-0" />
                        {item.active_payment_count} aktif ödeme
                      </span>
                    </div>

                    <div className="text-right">
                      <p className="text-[11px] text-muted-foreground">
                        Aylık tahmini
                      </p>
                      <p className="text-base font-semibold tabular-nums text-foreground sm:text-lg">
                        {formatTRY(item.monthly_total)}
                      </p>
                    </div>
                  </div>
                </CardContent>
              </Card>
            </Link>
          ))}
        </div>
      )}
    </section>
  )
}
