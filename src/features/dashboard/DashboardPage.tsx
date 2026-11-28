import { useMemo } from 'react'
import { Link } from 'react-router'
import { ArrowRight, CalendarClock, Plus } from 'lucide-react'
import { Button } from '@/components/ui/button'
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card'
import { useWorkspaceBootstrap } from '@/features/auth/useWorkspaceBootstrap'
import {
  CATEGORY_LABELS,
  formatDateTR,
  FREQUENCY_LABELS,
} from '@/features/payments/constants'
import { formatTRY, isZeroAmount } from '@/lib/money'
import { DonutChartCard, type DonutSliceInput } from './DonutChartCard'
import { useWorkspaceDashboard } from './useDashboard'

const monthYearFormatter = new Intl.DateTimeFormat('tr-TR', {
  month: 'long',
  year: 'numeric',
})

function formatMonthYearFromIso(iso: string): string {
  const [y, m] = iso.split('-').map(Number)
  if (!y || !m) return 'Bu ay'
  const raw = monthYearFormatter.format(new Date(y, m - 1, 1))
  return raw.charAt(0).toLocaleUpperCase('tr-TR') + raw.slice(1)
}

function formatDaysUntil(days: number): string {
  if (days === 0) return 'Bugün'
  if (days === 1) return 'Yarın'
  return `${days} gün sonra`
}

export function DashboardPage() {
  const { activeWorkspace } = useWorkspaceBootstrap()
  const workspaceId = activeWorkspace?.id ?? null
  const { data, isLoading, error } = useWorkspaceDashboard(workspaceId)

  const categorySlices: DonutSliceInput[] = useMemo(() => {
    if (!data) return []
    return data.by_category.map((item) => ({
      key: item.category,
      label: CATEGORY_LABELS[item.category] ?? item.category,
      amount: item.monthly_total,
    }))
  }, [data])

  const paymentSlices: DonutSliceInput[] = useMemo(() => {
    if (!data) return []
    return data.by_payment.map((item, idx) => ({
      key: item.id ?? `other-${idx}`,
      label: item.name,
      amount: item.monthly_total,
    }))
  }, [data])

  return (
    <section className="space-y-6">
      {/* Üst Başlık ve + Ödeme Ekle */}
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div className="space-y-1">
          <h1 className="text-2xl font-semibold tracking-tight text-foreground">
            Ana Sayfa
          </h1>
          <p className="text-sm text-muted-foreground">
            Düzenli ödemelerinizden hesaplanan tahmini maliyet özeti.
          </p>
        </div>

        <Link to="/payments/new" className="w-full sm:w-auto">
          <Button className="w-full sm:w-auto">
            <Plus className="size-4" />
            Ödeme Ekle
          </Button>
        </Link>
      </div>

      {isLoading && (
        <Card>
          <CardContent className="py-12 text-center text-sm text-muted-foreground">
            Özet bilgiler yükleniyor…
          </CardContent>
        </Card>
      )}

      {error && (
        <div
          role="alert"
          className="rounded-xl border border-destructive/25 bg-destructive/8 p-4 text-sm text-destructive"
        >
          Özet veriler yüklenirken bir hata oluştu. Lütfen sayfayı yenileyin.
        </div>
      )}

      {!isLoading && !error && data && (
        <>
          {/* 3 Sade Özet Kartı */}
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
            <Card>
              <CardHeader className="pb-2">
                <CardDescription>Bu Ay Planlanan Ödemeler</CardDescription>
                <CardTitle className="text-2xl tabular-nums text-primary sm:text-3xl">
                  {formatTRY(data.current_month_planned_total)}
                </CardTitle>
              </CardHeader>
              <CardContent className="pt-0">
                <p className="text-xs text-muted-foreground">
                  {data.current_month_planned_count > 0
                    ? `${formatMonthYearFromIso(data.today)} için ${data.current_month_planned_count} planlı vade`
                    : `${formatMonthYearFromIso(data.today)} için planlı vade bulunmuyor`}
                </p>
              </CardContent>
            </Card>

            <Card>
              <CardHeader className="pb-2">
                <CardDescription>12 Aylık Tahmini Maliyet</CardDescription>
                <CardTitle className="text-2xl tabular-nums text-foreground sm:text-3xl">
                  {formatTRY(data.yearly_total)}
                </CardTitle>
                <p className="pt-0.5 text-xs font-medium tabular-nums text-muted-foreground">
                  Aylık ortalama maliyet:{' '}
                  <span className="text-foreground/85">
                    {formatTRY(data.monthly_total)}
                  </span>
                </p>
              </CardHeader>
              <CardContent className="pt-0">
                <p className="text-xs text-muted-foreground">
                  Mevcut ödeme düzeniniz 12 ay devam ederse oluşacak tahmini
                  maliyet.
                </p>
              </CardContent>
            </Card>

            <Card>
              <CardHeader className="pb-2">
                <CardDescription>Aktif Ödeme</CardDescription>
                <CardTitle className="text-2xl tabular-nums text-foreground sm:text-3xl">
                  {data.active_count}
                </CardTitle>
              </CardHeader>
              <CardContent className="pt-0">
                <p className="text-xs text-muted-foreground">
                  Ücretsiz denemeler dahil aktif kayıtlar
                </p>
              </CardContent>
            </Card>
          </div>

          {/* İki Ayrı Pasta Grafik */}
          <div className="grid grid-cols-1 gap-4 xl:grid-cols-2">
            <DonutChartCard
              title="Kategoriye Göre Aylık Maliyet"
              description="Hangi kategorinin aylık bütçenizde daha büyük yer tuttuğunu görün."
              slices={categorySlices}
              emptyMessage="Kategori dağılımı için tutarı 0 ₺ üzerinde en az bir aktif ödeme ekleyin."
            />

            <DonutChartCard
              title="Ödeme Adına Göre Aylık Maliyet"
              description="En yüksek maliyetli ilk 5 ödeme ve kalanların özeti."
              slices={paymentSlices}
              emptyMessage="Ödeme dağılımı için tutarı 0 ₺ üzerinde en az bir aktif ödeme ekleyin."
            />
          </div>

          {/* Yaklaşan Ödemeler */}
          <Card>
            <CardHeader className="flex flex-row items-center justify-between gap-3 space-y-0">
              <div className="space-y-1">
                <CardTitle className="text-base sm:text-lg">
                  Yaklaşan Ödemeler
                </CardTitle>
                <CardDescription>
                  Sıradaki en yakın yenileme tarihleri
                </CardDescription>
              </div>
              <Link
                to="/payments"
                className="inline-flex items-center gap-1 text-sm font-medium text-primary hover:underline"
              >
                <span>Tümü</span>
                <ArrowRight className="size-4" />
              </Link>
            </CardHeader>

            <CardContent>
              {data.upcoming_payments.length === 0 ? (
                <div className="flex flex-col items-center gap-3 rounded-xl border border-dashed border-border bg-secondary/35 py-8 text-center">
                  <p className="text-sm text-muted-foreground">
                    Yaklaşan bir yenileme tarihi bulunmuyor.
                  </p>
                  <Link to="/payments/new">
                    <Button variant="outline" size="sm">
                      <Plus className="size-4" />
                      Ödeme Ekle
                    </Button>
                  </Link>
                </div>
              ) : (
                <ul className="divide-y divide-border">
                  {data.upcoming_payments.map((item) => {
                    const isFree = isZeroAmount(item.amount)
                    return (
                      <li key={item.id}>
                        <Link
                          to={`/payments/${item.id}/edit`}
                          className="flex flex-col gap-2 py-3.5 transition-colors hover:bg-secondary/40 sm:flex-row sm:items-center sm:justify-between sm:rounded-lg sm:px-2"
                        >
                          <div className="min-w-0 space-y-1">
                            <div className="flex flex-wrap items-center gap-2">
                              <span className="truncate font-medium text-foreground">
                                {item.name}
                              </span>
                              <span className="rounded-full bg-secondary px-2 py-0.5 text-xs text-secondary-foreground">
                                {CATEGORY_LABELS[item.category] ?? item.category}
                              </span>
                              {isFree && (
                                <span className="rounded-full bg-accent px-2 py-0.5 text-xs font-medium text-accent-foreground">
                                  Ücretsiz
                                </span>
                              )}
                            </div>
                            <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-xs text-muted-foreground">
                              <span>
                                {FREQUENCY_LABELS[item.frequency] ??
                                  item.frequency}
                              </span>
                              <span className="inline-flex items-center gap-1">
                                <CalendarClock className="size-3.5 shrink-0" />
                                {formatDateTR(item.effective_next_due_date)} (
                                {formatDaysUntil(item.days_until)})
                              </span>
                            </div>
                          </div>

                          <div className="shrink-0 text-left font-semibold tabular-nums text-foreground sm:text-right">
                            {formatTRY(item.amount)}
                          </div>
                        </Link>
                      </li>
                    )
                  })}
                </ul>
              )}
            </CardContent>
          </Card>
        </>
      )}
    </section>
  )
}
