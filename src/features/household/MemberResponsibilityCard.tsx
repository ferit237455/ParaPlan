import { useMemo } from 'react'
import Decimal from 'decimal.js-light'
import { Info } from 'lucide-react'
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card'
import { formatTRY } from '@/lib/money'
import { cn } from '@/lib/utils'
import type { HouseholdAssigneeSlice } from './api'

interface MemberResponsibilityCardProps {
  items: HouseholdAssigneeSlice[]
}

export function MemberResponsibilityCard({
  items,
}: MemberResponsibilityCardProps) {
  const computed = useMemo(() => {
    let total = new Decimal(0)
    for (const item of items) {
      total = total.plus(new Decimal(item.monthly_total))
    }

    if (total.eq(0)) {
      return { assigned: [], unassigned: null }
    }

    const mapped = items.map((item) => {
      const value = new Decimal(item.monthly_total)
      const ratio = value.div(total).times(100)
      const widthPercent = Math.min(100, Math.max(2, Number(ratio.toFixed(1))))
      const percentText = ratio.toFixed(1).replace('.', ',')
      return {
        ...item,
        widthPercent,
        percentText,
      }
    })

    return {
      assigned: mapped.filter((x) => !x.is_unassigned),
      unassigned: mapped.find((x) => x.is_unassigned) ?? null,
    }
  }, [items])

  const hasData =
    computed.assigned.length > 0 || computed.unassigned !== null

  return (
    <Card className="flex flex-col">
      <CardHeader>
        <CardTitle className="text-base sm:text-lg">
          Üye Sorumluluk Özeti
        </CardTitle>
        <CardDescription>
          Atanmış düzenli ödemelerin aylık eşdeğer tutar dağılımı.
        </CardDescription>
      </CardHeader>

      <CardContent className="flex flex-1 flex-col justify-between gap-4">
        {!hasData ? (
          <div className="flex min-h-48 items-center justify-center rounded-xl border border-dashed border-border bg-secondary/35 p-6 text-center text-sm text-muted-foreground">
            Ücretli aktif hane ödemesi eklendiğinde sorumluluk dağılımı burada
            görünür.
          </div>
        ) : (
          <div className="space-y-4">
            {computed.assigned.length > 0 && (
              <ul className="space-y-3.5">
                {computed.assigned.map((row) => (
                  <li key={row.user_id ?? row.full_name} className="space-y-1.5">
                    <div className="flex items-baseline justify-between gap-3 text-sm">
                      <div className="flex min-w-0 items-center gap-2">
                        <span className="truncate font-medium text-foreground">
                          {row.full_name}
                        </span>
                        <span className="shrink-0 text-xs text-muted-foreground">
                          {row.item_count} ödeme
                        </span>
                      </div>
                      <div className="flex shrink-0 items-baseline gap-2 tabular-nums">
                        <span className="font-semibold text-foreground">
                          {formatTRY(row.monthly_total)}
                        </span>
                        <span className="w-11 text-right text-xs text-muted-foreground">
                          %{row.percentText}
                        </span>
                      </div>
                    </div>
                    <div className="h-2 w-full overflow-hidden rounded-full bg-secondary">
                      <div
                        className="h-full rounded-full bg-primary transition-[width] duration-300"
                        style={{ width: `${row.widthPercent}%` }}
                      />
                    </div>
                  </li>
                ))}
              </ul>
            )}

            {computed.unassigned && (
              <div
                className={cn(
                  'space-y-1.5',
                  computed.assigned.length > 0 &&
                    'border-t border-border pt-3.5',
                )}
              >
                <div className="flex items-baseline justify-between gap-3 text-sm">
                  <div className="flex min-w-0 items-center gap-2">
                    <span className="truncate font-medium text-foreground">
                      Ortak (Atanmamış)
                    </span>
                    <span className="shrink-0 rounded-full bg-secondary px-2 py-0.5 text-[11px] font-medium text-secondary-foreground">
                      {computed.unassigned.item_count} ödeme
                    </span>
                  </div>
                  <div className="flex shrink-0 items-baseline gap-2 tabular-nums">
                    <span className="font-semibold text-foreground">
                      {formatTRY(computed.unassigned.monthly_total)}
                    </span>
                    <span className="w-11 text-right text-xs text-muted-foreground">
                      %{computed.unassigned.percentText}
                    </span>
                  </div>
                </div>
                <div className="h-2 w-full overflow-hidden rounded-full bg-secondary">
                  <div
                    className="h-full rounded-full bg-[var(--chart-5)] transition-[width] duration-300"
                    style={{ width: `${computed.unassigned.widthPercent}%` }}
                  />
                </div>
              </div>
            )}
          </div>
        )}

        <div className="flex items-start gap-2 rounded-xl border border-border bg-secondary/45 px-3.5 py-2.5 text-xs leading-relaxed text-muted-foreground">
          <Info className="mt-0.5 size-4 shrink-0 text-primary" />
          <p>
            Bu özet yalnızca bildirim ve takip sorumluluğu atamasını gösterir;
            kişi başı borç veya gider bölüştürme değildir.
          </p>
        </div>
      </CardContent>
    </Card>
  )
}
