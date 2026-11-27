import { useMemo, useState } from 'react'
import { Link } from 'react-router'
import {
  Calendar as CalendarIcon,
  ChevronLeft,
  ChevronRight,
  Eye,
  Pencil,
} from 'lucide-react'
import { Button } from '@/components/ui/button'
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card'
import { useAuth } from '@/features/auth/authContext'
import { useWorkspaceBootstrap } from '@/features/auth/useWorkspaceBootstrap'
import { useHouseholdDetail } from '@/features/household/useHouseholds'
import {
  CATEGORY_LABELS,
  formatDateTR,
  FREQUENCY_LABELS,
  getTodayIsoTR,
} from '@/features/payments/constants'
import { useWorkspacePayments } from '@/features/payments/usePayments'
import { formatTRY, isZeroAmount } from '@/lib/money'
import { cn } from '@/lib/utils'
import {
  buildMonthGrid,
  formatMonthYearTR,
  groupPaymentsByDateForMonth,
  parseIsoDate,
  shiftMonth,
  toIsoDate,
  WEEKDAY_LABELS_TR,
} from './calendarUtils'

export function CalendarPage() {
  const { user } = useAuth()
  const { activeWorkspace } = useWorkspaceBootstrap()
  const workspaceId = activeWorkspace?.id ?? null
  const isHousehold = activeWorkspace?.type === 'household'

  const {
    data: payments = [],
    isLoading,
    error,
  } = useWorkspacePayments(workspaceId)
  const { data: householdDetail } = useHouseholdDetail(
    isHousehold && workspaceId ? workspaceId : undefined,
  )

  const todayIso = useMemo(() => getTodayIsoTR(), [])
  const todayParsed = useMemo(
    () => parseIsoDate(todayIso) ?? { year: 2026, month: 1, day: 1 },
    [todayIso],
  )

  const [viewYear, setViewYear] = useState(todayParsed.year)
  const [viewMonth, setViewMonth] = useState(todayParsed.month)
  const [selectedDate, setSelectedDate] = useState(todayIso)

  const cells = useMemo(
    () => buildMonthGrid(viewYear, viewMonth),
    [viewYear, viewMonth],
  )

  const paymentsByDate = useMemo(
    () => groupPaymentsByDateForMonth(payments, viewYear, viewMonth),
    [payments, viewYear, viewMonth],
  )

  const memberNameMap = useMemo(() => {
    const map = new Map<string, string>()
    for (const m of householdDetail?.members ?? []) {
      map.set(m.user_id, m.full_name)
    }
    return map
  }, [householdDetail?.members])

  const myHouseholdRole = householdDetail?.my_role ?? null

  const workspaceLabel = activeWorkspace
    ? activeWorkspace.type === 'personal'
      ? 'Kişisel Alan'
      : `Hane: ${activeWorkspace.name}`
    : 'Kişisel Alan'

  const selectedDayPayments = paymentsByDate.get(selectedDate) ?? []
  const isViewingTodayMonth =
    viewYear === todayParsed.year && viewMonth === todayParsed.month

  const handleChangeMonth = (delta: number) => {
    const next = shiftMonth(viewYear, viewMonth, delta)
    setViewYear(next.year)
    setViewMonth(next.month)
    if (next.year === todayParsed.year && next.month === todayParsed.month) {
      setSelectedDate(todayIso)
    } else {
      setSelectedDate(toIsoDate(next.year, next.month, 1))
    }
  }

  const handleGoToday = () => {
    setViewYear(todayParsed.year)
    setViewMonth(todayParsed.month)
    setSelectedDate(todayIso)
  }

  const handleSelectCell = (
    iso: string,
    cellYear: number,
    cellMonth: number,
    inCurrentMonth: boolean,
  ) => {
    if (!inCurrentMonth) {
      setViewYear(cellYear)
      setViewMonth(cellMonth)
    }
    setSelectedDate(iso)
  }

  return (
    <section className="space-y-6">
      {/* Başlık ve ay gezinme kontrolleri */}
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div className="space-y-1">
          <h1 className="text-2xl font-semibold tracking-tight text-foreground">
            Takvim
          </h1>
          <p className="text-sm text-muted-foreground">
            Aktif çalışma alanı ({workspaceLabel}) için aylık ödeme tarihleri.
          </p>
        </div>

        <div className="flex items-center justify-between gap-2 sm:justify-end">
          <Button
            type="button"
            variant="outline"
            size="sm"
            onClick={handleGoToday}
            disabled={isViewingTodayMonth && selectedDate === todayIso}
            className="h-10"
          >
            Bugün
          </Button>

          <div className="flex items-center gap-1 rounded-xl border border-border bg-card p-1">
            <Button
              type="button"
              variant="ghost"
              size="icon"
              aria-label="Önceki ay"
              onClick={() => handleChangeMonth(-1)}
              className="size-8"
            >
              <ChevronLeft className="size-4" />
            </Button>
            <span
              data-testid="calendar-month-label"
              className="min-w-32 px-2 text-center text-sm font-semibold text-foreground"
            >
              {formatMonthYearTR(viewYear, viewMonth)}
            </span>
            <Button
              type="button"
              variant="ghost"
              size="icon"
              aria-label="Sonraki ay"
              onClick={() => handleChangeMonth(1)}
              className="size-8"
            >
              <ChevronRight className="size-4" />
            </Button>
          </div>
        </div>
      </div>

      {isLoading && (
        <Card>
          <CardContent className="py-12 text-center text-sm text-muted-foreground">
            Takvim verileri yükleniyor…
          </CardContent>
        </Card>
      )}

      {error && (
        <div
          role="alert"
          className="rounded-xl border border-destructive/25 bg-destructive/8 p-4 text-sm text-destructive"
        >
          Ödeme tarihleri yüklenirken bir hata oluştu. Lütfen sayfayı yenileyin.
        </div>
      )}

      {!isLoading && !error && (
        <div className="grid grid-cols-1 gap-6 lg:grid-cols-[minmax(0,1fr)_360px] lg:items-start">
          {/* Aylık Takvim Izgarası */}
          <Card>
            <CardContent className="p-3 sm:p-5">
              {/* Haftanın günleri (Pzt - Paz) */}
              <div className="mb-2 grid grid-cols-7 gap-1 text-center">
                {WEEKDAY_LABELS_TR.map((dayName) => (
                  <div
                    key={dayName}
                    className="py-1.5 text-xs font-medium text-muted-foreground"
                  >
                    {dayName}
                  </div>
                ))}
              </div>

              {/* Gün hücreleri */}
              <div
                role="grid"
                aria-label={`${formatMonthYearTR(viewYear, viewMonth)} ödeme takvimi`}
                className="grid grid-cols-7 gap-1 sm:gap-1.5"
              >
                {cells.map((cell) => {
                  const dayPayments = cell.inCurrentMonth
                    ? (paymentsByDate.get(cell.iso) ?? [])
                    : []
                  const count = dayPayments.length
                  const isToday = cell.iso === todayIso
                  const isSelected = cell.iso === selectedDate

                  return (
                    <button
                      key={cell.iso}
                      type="button"
                      data-date={cell.iso}
                      aria-pressed={isSelected}
                      aria-label={
                        count > 0
                          ? `${formatDateTR(cell.iso)}, ${count} ödeme`
                          : formatDateTR(cell.iso)
                      }
                      onClick={() =>
                        handleSelectCell(
                          cell.iso,
                          cell.year,
                          cell.month,
                          cell.inCurrentMonth,
                        )
                      }
                      className={cn(
                        'relative flex min-h-14 flex-col items-center justify-between rounded-xl border p-1.5 text-left transition-colors cursor-pointer sm:min-h-20 sm:items-stretch sm:p-2',
                        !cell.inCurrentMonth &&
                          'border-transparent bg-transparent text-muted-foreground/40 hover:bg-secondary/40',
                        cell.inCurrentMonth &&
                          !isSelected &&
                          count === 0 &&
                          'border-transparent bg-background/60 text-foreground hover:border-border hover:bg-secondary/50',
                        cell.inCurrentMonth &&
                          !isSelected &&
                          count > 0 &&
                          'border-primary/25 bg-accent/35 text-foreground hover:border-primary/50 hover:bg-accent/55',
                        isSelected &&
                          'border-primary bg-primary text-primary-foreground shadow-xs',
                        isToday && !isSelected && 'ring-1 ring-primary/60',
                      )}
                    >
                      <div className="flex w-full items-center justify-between gap-1">
                        <span
                          className={cn(
                            'text-xs font-medium tabular-nums sm:text-sm',
                            isToday && !isSelected && 'font-bold text-primary',
                            isSelected && 'font-semibold',
                          )}
                        >
                          {cell.day}
                        </span>

                        {count > 1 && (
                          <span
                            className={cn(
                              'hidden rounded-full px-1.5 py-0.5 text-[10px] font-semibold leading-none sm:inline-flex',
                              isSelected
                                ? 'bg-primary-foreground/20 text-primary-foreground'
                                : 'bg-primary text-primary-foreground',
                            )}
                          >
                            {count}
                          </span>
                        )}
                      </div>

                      {/* Mobil ödeme göstergesi */}
                      {count > 0 && (
                        <div className="mt-1 flex items-center justify-center gap-0.5 sm:hidden">
                          <span
                            className={cn(
                              'size-1.5 rounded-full',
                              isSelected
                                ? 'bg-primary-foreground'
                                : 'bg-primary',
                            )}
                          />
                          {count > 1 && (
                            <span
                              className={cn(
                                'text-[10px] font-semibold leading-none',
                                isSelected
                                  ? 'text-primary-foreground'
                                  : 'text-primary',
                              )}
                            >
                              {count}
                            </span>
                          )}
                        </div>
                      )}

                      {/* Masaüstü kompakt ödeme etiketi */}
                      {count > 0 && (
                        <div className="mt-1 hidden w-full space-y-0.5 sm:block">
                          <p
                            className={cn(
                              'truncate text-[11px] font-medium leading-tight',
                              isSelected
                                ? 'text-primary-foreground'
                                : 'text-foreground',
                            )}
                          >
                            {dayPayments[0].name}
                          </p>
                          {count > 1 && (
                            <p
                              className={cn(
                                'text-[10px] leading-tight',
                                isSelected
                                  ? 'text-primary-foreground/85'
                                  : 'text-primary',
                              )}
                            >
                              +{count - 1} ödeme daha
                            </p>
                          )}
                        </div>
                      )}
                    </button>
                  )
                })}
              </div>
            </CardContent>
          </Card>

          {/* Seçili Gün Ödeme Detayları */}
          <Card className="lg:sticky lg:top-20">
            <CardHeader className="pb-3">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <CardTitle
                  data-testid="calendar-selected-date"
                  className="text-base sm:text-lg"
                >
                  {formatDateTR(selectedDate)}
                </CardTitle>
                {selectedDate === todayIso && (
                  <span className="rounded-full bg-accent px-2.5 py-0.5 text-xs font-medium text-accent-foreground">
                    Bugün
                  </span>
                )}
              </div>
              <CardDescription>
                {selectedDayPayments.length > 0
                  ? `${selectedDayPayments.length} planlı ödeme`
                  : 'Seçili güne ait ödeme özeti'}
              </CardDescription>
            </CardHeader>

            <CardContent>
              {selectedDayPayments.length === 0 ? (
                <div className="flex flex-col items-center gap-2 rounded-xl border border-dashed border-border bg-secondary/35 px-4 py-10 text-center">
                  <div className="flex size-10 items-center justify-center rounded-xl bg-secondary text-muted-foreground">
                    <CalendarIcon className="size-5" />
                  </div>
                  <p className="text-sm font-medium text-foreground">
                    Bu günde ödeme bulunmuyor
                  </p>
                  <p className="text-xs text-muted-foreground">
                    İşaretli günlere tıklayarak o güne ait düzenli ödemeleri
                    görebilirsiniz.
                  </p>
                </div>
              ) : (
                <ul className="space-y-3">
                  {selectedDayPayments.map((payment) => {
                    const isFree = isZeroAmount(payment.amount)
                    const categoryLabel =
                      CATEGORY_LABELS[payment.category] ?? payment.category
                    const frequencyLabel =
                      FREQUENCY_LABELS[payment.frequency] ?? payment.frequency
                    const assigneeLabel = isHousehold
                      ? payment.assigned_to
                        ? (memberNameMap.get(payment.assigned_to) ??
                          'Hane Üyesi')
                        : 'Ortak'
                      : null
                    const canManage =
                      !isHousehold ||
                      payment.created_by === user?.id ||
                      myHouseholdRole === 'owner' ||
                      myHouseholdRole === 'admin'

                    return (
                      <li
                        key={payment.id}
                        className="rounded-xl border border-border bg-background/70 p-3.5"
                      >
                        <div className="flex items-start justify-between gap-3">
                          <div className="min-w-0 space-y-1">
                            <div className="flex flex-wrap items-center gap-1.5">
                              <p className="truncate text-sm font-semibold text-foreground">
                                {payment.name}
                              </p>
                              {isFree && (
                                <span className="rounded-full bg-accent px-2 py-0.5 text-[10px] font-medium text-accent-foreground">
                                  Ücretsiz
                                </span>
                              )}
                            </div>

                            <div className="flex flex-wrap items-center gap-1.5 text-xs text-muted-foreground">
                              <span className="rounded-full bg-secondary px-2 py-0.5 text-[11px] font-medium text-secondary-foreground">
                                {categoryLabel}
                              </span>
                              <span>·</span>
                              <span>{frequencyLabel}</span>
                            </div>
                          </div>

                          <p className="shrink-0 text-sm font-semibold tabular-nums text-foreground">
                            {formatTRY(payment.amount)}
                          </p>
                        </div>

                        <div className="mt-3 flex flex-wrap items-center justify-between gap-2 border-t border-border pt-2.5 text-xs">
                          <div className="flex flex-wrap items-center gap-1.5 text-muted-foreground">
                            <span className="rounded-full bg-secondary/70 px-2 py-0.5 text-[11px] font-medium text-secondary-foreground">
                              {workspaceLabel}
                            </span>
                            {assigneeLabel && (
                              <span className="rounded-full bg-accent/60 px-2 py-0.5 text-[11px] font-medium text-accent-foreground">
                                Sorumlu: {assigneeLabel}
                              </span>
                            )}
                          </div>

                          <Link to={`/payments/${payment.id}/edit`}>
                            <Button
                              type="button"
                              variant="ghost"
                              size="sm"
                              className="h-8 px-2.5 text-xs"
                            >
                              {canManage ? (
                                <>
                                  <Pencil className="size-3.5" />
                                  Düzenle
                                </>
                              ) : (
                                <>
                                  <Eye className="size-3.5" />
                                  Detay
                                </>
                              )}
                            </Button>
                          </Link>
                        </div>
                      </li>
                    )
                  })}
                </ul>
              )}
            </CardContent>
          </Card>
        </div>
      )}
    </section>
  )
}
