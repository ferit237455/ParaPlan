import { useMemo, useState } from 'react'
import Decimal from 'decimal.js-light'
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card'
import { formatTRY } from '@/lib/money'
import { cn } from '@/lib/utils'

export interface DonutSliceInput {
  key: string
  label: string
  amount: string
  sublabel?: string
}

interface DonutChartCardProps {
  title: string
  description: string
  slices: DonutSliceInput[]
  emptyMessage: string
}

// Yeşil-krem fintech paletine uyumlu, sakin ve yüksek kontrastlı 6 renk
const CHART_PALETTE = [
  '#14532d', // derin orman yeşili
  '#2f7d4f', // zümrüt yeşili
  '#5fa378', // adaçayı yeşili
  '#94b99d', // açık adaçayı
  '#b69154', // sıcak kehribar-kum
  '#7c8a7e', // taş grisi (Diğer / 6. dilim)
]

const RADIUS = 68
const STROKE_WIDTH = 24
const CIRCUMFERENCE = 2 * Math.PI * RADIUS

export function DonutChartCard({
  title,
  description,
  slices,
  emptyMessage,
}: DonutChartCardProps) {
  const [activeKey, setActiveKey] = useState<string | null>(null)

  const computed = useMemo(() => {
    let total = new Decimal(0)
    for (const s of slices) {
      total = total.plus(new Decimal(s.amount))
    }

    if (total.eq(0)) {
      return { totalText: '0.00', segments: [] }
    }

    let cumulativeRatio = new Decimal(0)

    const segments = slices.map((slice, index) => {
      const value = new Decimal(slice.amount)
      const ratio = value.div(total)
      const percentText = ratio.times(100).toFixed(1).replace('.', ',')
      const dashLength = Number(ratio.times(CIRCUMFERENCE).toFixed(4))
      const dashOffset = Number(
        cumulativeRatio.times(CIRCUMFERENCE).neg().toFixed(4),
      )
      cumulativeRatio = cumulativeRatio.plus(ratio)

      return {
        ...slice,
        color: CHART_PALETTE[index % CHART_PALETTE.length],
        percentText,
        dashLength,
        dashOffset,
      }
    })

    return {
      totalText: total.toFixed(2),
      segments,
    }
  }, [slices])

  const activeSegment =
    computed.segments.find((seg) => seg.key === activeKey) ?? null

  return (
    <Card className="flex flex-col">
      <CardHeader>
        <CardTitle className="text-base sm:text-lg">{title}</CardTitle>
        <CardDescription>{description}</CardDescription>
      </CardHeader>

      <CardContent className="flex flex-1 flex-col justify-center">
        {computed.segments.length === 0 ? (
          <div className="flex min-h-48 items-center justify-center rounded-xl border border-dashed border-border bg-secondary/35 p-6 text-center text-sm text-muted-foreground">
            {emptyMessage}
          </div>
        ) : (
          <div className="flex flex-col items-center gap-6 sm:flex-row sm:items-center">
            {/* SVG Donut Grafik */}
            <div className="relative flex size-44 shrink-0 items-center justify-center">
              <svg
                viewBox="0 0 180 180"
                className="size-full -rotate-90"
                role="img"
                aria-label={title}
              >
                <circle
                  cx="90"
                  cy="90"
                  r={RADIUS}
                  fill="none"
                  stroke="currentColor"
                  strokeWidth={STROKE_WIDTH}
                  className="text-secondary"
                />
                {computed.segments.map((seg) => {
                  const isFocused = activeKey === null || activeKey === seg.key
                  return (
                    <circle
                      key={seg.key}
                      cx="90"
                      cy="90"
                      r={RADIUS}
                      fill="none"
                      stroke={seg.color}
                      strokeWidth={
                        activeKey === seg.key ? STROKE_WIDTH + 3 : STROKE_WIDTH
                      }
                      strokeDasharray={`${seg.dashLength} ${CIRCUMFERENCE}`}
                      strokeDashoffset={seg.dashOffset}
                      className="cursor-pointer transition-all duration-200"
                      style={{ opacity: isFocused ? 1 : 0.35 }}
                      onMouseEnter={() => setActiveKey(seg.key)}
                      onMouseLeave={() => setActiveKey(null)}
                      onClick={() =>
                        setActiveKey((prev) =>
                          prev === seg.key ? null : seg.key,
                        )
                      }
                    />
                  )
                })}
              </svg>

              {/* Merkez Bilgi */}
              <div className="pointer-events-none absolute inset-0 flex flex-col items-center justify-center px-6 text-center">
                <span className="max-w-full truncate text-[11px] font-medium text-muted-foreground">
                  {activeSegment ? activeSegment.label : 'Aylık Toplam'}
                </span>
                <span className="mt-0.5 text-sm font-semibold tabular-nums text-foreground">
                  {formatTRY(
                    activeSegment ? activeSegment.amount : computed.totalText,
                  )}
                </span>
                {activeSegment && (
                  <span className="text-[11px] font-medium text-primary">
                    %{activeSegment.percentText}
                  </span>
                )}
              </div>
            </div>

            {/* Okunaklı Legend Listesi */}
            <ul className="w-full min-w-0 flex-1 space-y-2">
              {computed.segments.map((seg) => {
                const isSelected = activeKey === seg.key
                return (
                  <li key={seg.key}>
                    <button
                      type="button"
                      onMouseEnter={() => setActiveKey(seg.key)}
                      onMouseLeave={() => setActiveKey(null)}
                      onClick={() =>
                        setActiveKey((prev) =>
                          prev === seg.key ? null : seg.key,
                        )
                      }
                      className={cn(
                        'flex w-full items-center justify-between gap-3 rounded-lg px-2.5 py-1.5 text-left text-sm transition-colors cursor-pointer',
                        isSelected ? 'bg-accent/70' : 'hover:bg-secondary/60',
                      )}
                    >
                      <span className="flex min-w-0 items-center gap-2.5">
                        <span
                          className="size-2.5 shrink-0 rounded-full"
                          style={{ backgroundColor: seg.color }}
                        />
                        <span className="truncate font-medium text-foreground">
                          {seg.label}
                        </span>
                      </span>
                      <span className="flex shrink-0 items-baseline gap-2 tabular-nums">
                        <span className="font-semibold text-foreground">
                          {formatTRY(seg.amount)}
                        </span>
                        <span className="w-11 text-right text-xs text-muted-foreground">
                          %{seg.percentText}
                        </span>
                      </span>
                    </button>
                  </li>
                )
              })}
            </ul>
          </div>
        )}
      </CardContent>
    </Card>
  )
}
