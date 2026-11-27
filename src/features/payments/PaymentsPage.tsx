import { useMemo, useState } from 'react'
import { Link } from 'react-router'
import { CalendarClock, Pause, Pencil, Play, Plus } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { Card, CardContent } from '@/components/ui/card'
import { useAuth } from '@/features/auth/authContext'
import { useWorkspaceBootstrap } from '@/features/auth/useWorkspaceBootstrap'
import { useHouseholdDetail } from '@/features/household/useHouseholds'
import { formatTRY, isZeroAmount } from '@/lib/money'
import { cn } from '@/lib/utils'
import type { WorkspacePaymentRow } from './api'
import {
  CATEGORY_LABELS,
  formatDateTR,
  FREQUENCY_LABELS,
} from './constants'
import { useTogglePaymentActive, useWorkspacePayments } from './usePayments'

type PaymentFilter = 'active' | 'paused' | 'all'

const FILTER_OPTIONS: { value: PaymentFilter; label: string }[] = [
  { value: 'active', label: 'Aktif' },
  { value: 'paused', label: 'Pasif' },
  { value: 'all', label: 'Tümü' },
]

function getPaymentStatus(row: WorkspacePaymentRow): 'active' | 'paused' {
  return row.is_active ? 'active' : 'paused'
}

export function PaymentsPage() {
  const { user } = useAuth()
  const { activeWorkspace } = useWorkspaceBootstrap()
  const workspaceId = activeWorkspace?.id ?? null
  const isHousehold = activeWorkspace?.type === 'household'
  const { data: householdDetail } = useHouseholdDetail(
    isHousehold && workspaceId ? workspaceId : undefined,
  )
  const { data: payments = [], isLoading, error } = useWorkspacePayments(workspaceId)
  const toggleActive = useTogglePaymentActive(workspaceId)
  const [filter, setFilter] = useState<PaymentFilter>('active')

  const memberNameMap = useMemo(() => {
    const map = new Map<string, string>()
    for (const m of householdDetail?.members ?? []) {
      map.set(m.user_id, m.full_name)
    }
    return map
  }, [householdDetail?.members])

  const myHouseholdRole = householdDetail?.my_role ?? null

  const counts = useMemo(() => {
    let active = 0
    let paused = 0
    for (const row of payments) {
      if (row.is_active) active += 1
      else paused += 1
    }
    return { active, paused, all: payments.length }
  }, [payments])

  const filtered = useMemo(() => {
    if (filter === 'all') return payments
    return payments.filter((row) => getPaymentStatus(row) === filter)
  }, [payments, filter])

  return (
    <section className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div className="space-y-1">
          <h1 className="text-2xl font-semibold tracking-tight text-foreground">
            Ödemeler
          </h1>
          <p className="text-sm text-muted-foreground">
            Düzenli ödemelerinizi ve aboneliklerinizi tek yerden yönetin.
          </p>
        </div>

        <Link to="/payments/new" className="w-full sm:w-auto">
          <Button className="w-full sm:w-auto">
            <Plus className="size-4" />
            Ödeme Ekle
          </Button>
        </Link>
      </div>

      {/* Sade filtre sekmeleri */}
      <div
        role="tablist"
        aria-label="Ödeme durumu filtresi"
        className="flex flex-wrap gap-2"
      >
        {FILTER_OPTIONS.map((opt) => {
          const isSelected = filter === opt.value
          return (
            <button
              key={opt.value}
              type="button"
              role="tab"
              aria-selected={isSelected}
              onClick={() => setFilter(opt.value)}
              className={cn(
                'inline-flex h-10 items-center gap-1.5 rounded-xl px-3.5 text-sm font-medium transition-colors cursor-pointer',
                isSelected
                  ? 'bg-primary text-primary-foreground'
                  : 'border border-border bg-card text-muted-foreground hover:bg-secondary hover:text-foreground',
              )}
            >
              <span>{opt.label}</span>
              <span
                className={cn(
                  'rounded-full px-1.5 py-0.5 text-xs',
                  isSelected
                    ? 'bg-primary-foreground/20 text-primary-foreground'
                    : 'bg-secondary text-secondary-foreground',
                )}
              >
                {counts[opt.value]}
              </span>
            </button>
          )
        })}
      </div>

      {isLoading && (
        <Card>
          <CardContent className="py-10 text-center text-sm text-muted-foreground">
            Ödemeler yükleniyor…
          </CardContent>
        </Card>
      )}

      {error && (
        <div
          role="alert"
          className="rounded-xl border border-destructive/25 bg-destructive/8 p-4 text-sm text-destructive"
        >
          Ödemeler yüklenirken bir hata oluştu. Lütfen sayfayı yenileyin.
        </div>
      )}

      {!isLoading && !error && filtered.length === 0 && (
        <Card>
          <CardContent className="flex flex-col items-center gap-4 py-12 text-center">
            <div className="space-y-1">
              <p className="text-base font-medium text-foreground">
                {payments.length === 0
                  ? 'Henüz ödeme eklemediniz'
                  : 'Bu filtrede ödeme bulunmuyor'}
              </p>
              <p className="text-sm text-muted-foreground">
                {payments.length === 0
                  ? 'İlk düzenli ödemenizi veya ücretsiz deneme aboneliğinizi ekleyerek başlayın.'
                  : 'Diğer sekmelere geçebilir veya yeni bir ödeme ekleyebilirsiniz.'}
              </p>
            </div>
            {payments.length === 0 && (
              <Link to="/payments/new">
                <Button>
                  <Plus className="size-4" />
                  İlk Ödemeyi Ekle
                </Button>
              </Link>
            )}
          </CardContent>
        </Card>
      )}

      {!isLoading && !error && filtered.length > 0 && (
        <div className="space-y-3">
          {filtered.map((item) => {
            const status = getPaymentStatus(item)
            const isFree = isZeroAmount(item.amount)
            const categoryLabel = CATEGORY_LABELS[item.category] ?? item.category
            const frequencyLabel = FREQUENCY_LABELS[item.frequency] ?? item.frequency
            const canManage =
              !isHousehold ||
              item.created_by === user?.id ||
              myHouseholdRole === 'owner' ||
              myHouseholdRole === 'admin'
            const assigneeLabel = isHousehold
              ? item.assigned_to
                ? (memberNameMap.get(item.assigned_to) ?? 'Hane Üyesi')
                : 'Ortak'
              : null

            return (
              <Card
                key={item.id}
                className={cn(
                  'transition-colors',
                  status !== 'active' && 'bg-card/70 opacity-85',
                )}
              >
                <CardContent className="p-4 sm:p-5">
                  <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
                    <div className="min-w-0 flex-1 space-y-1.5">
                      <div className="flex flex-wrap items-center gap-2">
                        <h2 className="truncate text-base font-semibold text-foreground">
                          {item.name}
                        </h2>
                        <span className="rounded-full bg-secondary px-2.5 py-0.5 text-xs font-medium text-secondary-foreground">
                          {categoryLabel}
                        </span>
                        {assigneeLabel && (
                          <span className="rounded-full bg-accent/60 px-2.5 py-0.5 text-xs font-medium text-accent-foreground">
                            Sorumlu: {assigneeLabel}
                          </span>
                        )}
                        {isFree && (
                          <span className="rounded-full bg-accent px-2.5 py-0.5 text-xs font-medium text-accent-foreground">
                            Ücretsiz
                          </span>
                        )}
                        {status === 'paused' && (
                          <span className="rounded-full border border-border bg-muted px-2.5 py-0.5 text-xs font-medium text-muted-foreground">
                            Pasif
                          </span>
                        )}
                      </div>

                      <div className="flex flex-wrap items-center gap-x-4 gap-y-1 text-xs text-muted-foreground sm:text-sm">
                        <span>{frequencyLabel}</span>

                        {status === 'active' && item.effective_next_due_date && (
                          <span className="inline-flex items-center gap-1">
                            <CalendarClock className="size-3.5 shrink-0" />
                            Sonraki: {formatDateTR(item.effective_next_due_date)}
                          </span>
                        )}

                        {item.end_date && (
                          <span>Bitiş: {formatDateTR(item.end_date)}</span>
                        )}
                      </div>

                      {item.notes && (
                        <p className="line-clamp-2 text-xs text-muted-foreground">
                          {item.notes}
                        </p>
                      )}
                    </div>

                    <div className="flex flex-wrap items-center justify-between gap-3 border-t border-border pt-3 sm:flex-nowrap sm:justify-end sm:border-t-0 sm:pt-0">
                      <div className="text-left sm:text-right">
                        <p className="text-base font-semibold tabular-nums text-foreground sm:text-lg">
                          {formatTRY(item.amount)}
                        </p>
                        {item.frequency !== 'monthly' && !isFree && (
                          <p className="text-xs tabular-nums text-muted-foreground">
                            Aylık ~{formatTRY(item.monthly_equivalent)}
                          </p>
                        )}
                      </div>

                      <div className="flex shrink-0 items-center gap-1.5">
                        {canManage ? (
                          <>
                            <Button
                              type="button"
                              variant="outline"
                              size="icon"
                              disabled={toggleActive.isPending}
                              aria-label={
                                item.is_active ? 'Pasife al' : 'Aktifleştir'
                              }
                              title={item.is_active ? 'Pasife al' : 'Aktifleştir'}
                              onClick={() =>
                                toggleActive.mutate({
                                  id: item.id,
                                  isActive: !item.is_active,
                                })
                              }
                            >
                              {item.is_active ? (
                                <Pause className="size-4" />
                              ) : (
                                <Play className="size-4" />
                              )}
                            </Button>

                            <Link
                              to={`/payments/${item.id}/edit`}
                              aria-label={`${item.name} düzenle`}
                            >
                              <Button type="button" variant="outline" size="icon">
                                <Pencil className="size-4" />
                              </Button>
                            </Link>
                          </>
                        ) : (
                          <span className="rounded-full border border-border bg-secondary/50 px-2.5 py-1 text-xs text-muted-foreground">
                            Görüntüleme
                          </span>
                        )}
                      </div>
                    </div>
                  </div>
                </CardContent>
              </Card>
            )
          })}
        </div>
      )}
    </section>
  )
}
