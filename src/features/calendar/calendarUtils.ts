import type { WorkspacePaymentRow } from '@/features/payments/api'

export const WEEKDAY_LABELS_TR = [
  'Pzt',
  'Sal',
  'Çar',
  'Per',
  'Cum',
  'Cmt',
  'Paz',
] as const

const FREQUENCY_MONTH_STEP: Record<string, number> = {
  monthly: 1,
  quarterly: 3,
  semi_annual: 6,
  annual: 12,
}

export interface ParsedDate {
  year: number
  month: number // 1..12
  day: number // 1..31
}

export interface CalendarCell {
  iso: string
  year: number
  month: number
  day: number
  inCurrentMonth: boolean
}

export function parseIsoDate(iso: string): ParsedDate | null {
  const [y, m, d] = iso.split('-').map(Number)
  if (!y || !m || !d) return null
  return { year: y, month: m, day: d }
}

export function toIsoDate(year: number, month: number, day: number): string {
  const mm = String(month).padStart(2, '0')
  const dd = String(day).padStart(2, '0')
  return `${year}-${mm}-${dd}`
}

export function daysInMonth(year: number, month: number): number {
  return new Date(year, month, 0).getDate()
}

export function shiftMonth(
  year: number,
  month: number,
  delta: number,
): { year: number; month: number } {
  const totalMonths = year * 12 + (month - 1) + delta
  const nextYear = Math.floor(totalMonths / 12)
  const nextMonth = ((totalMonths % 12) + 12) % 12 + 1
  return { year: nextYear, month: nextMonth }
}

const monthYearFormatter = new Intl.DateTimeFormat('tr-TR', {
  month: 'long',
  year: 'numeric',
})

export function formatMonthYearTR(year: number, month: number): string {
  const raw = monthYearFormatter.format(new Date(year, month - 1, 1))
  return raw.charAt(0).toLocaleUpperCase('tr-TR') + raw.slice(1)
}

/**
 * Pazartesi başlangıçlı aylık takvim ızgarası (35 veya 42 hücre).
 */
export function buildMonthGrid(year: number, month: number): CalendarCell[] {
  const firstWeekdayMon0 = (new Date(year, month - 1, 1).getDay() + 6) % 7
  const totalDays = daysInMonth(year, month)
  const prev = shiftMonth(year, month, -1)
  const prevDays = daysInMonth(prev.year, prev.month)
  const next = shiftMonth(year, month, 1)

  const cells: CalendarCell[] = []

  // Önceki aydan tamamlayıcı günler
  for (let i = firstWeekdayMon0 - 1; i >= 0; i -= 1) {
    const day = prevDays - i
    cells.push({
      iso: toIsoDate(prev.year, prev.month, day),
      year: prev.year,
      month: prev.month,
      day,
      inCurrentMonth: false,
    })
  }

  // Mevcut ayın günleri
  for (let day = 1; day <= totalDays; day += 1) {
    cells.push({
      iso: toIsoDate(year, month, day),
      year,
      month,
      day,
      inCurrentMonth: true,
    })
  }

  // Son haftayı Pazar'a tamamla
  const trailing = (7 - (cells.length % 7)) % 7
  for (let day = 1; day <= trailing; day += 1) {
    cells.push({
      iso: toIsoDate(next.year, next.month, day),
      year: next.year,
      month: next.month,
      day,
      inCurrentMonth: false,
    })
  }

  return cells
}

/**
 * Veritabanındaki private.compute_next_due_date fonksiyonuyla birebir aynı
 * çapa tarih (next_due_date) + sıklık adım mantığını kullanarak, aktif bir
 * ödemenin verilen (year, month) ayındaki vade tarihini hesaplar.
 *
 * - Pasif ödemeler (is_active === false) dahil edilmez.
 * - 0 TL ücretsiz deneme ödemeleri dahil edilir.
 * - end_date ödeme tarihi olarak değerlendirilmez.
 * - Ay sonu gün sıkıştırması (örn. 31 Ocak -> 28 Şubat -> 31 Mart)
 *   PostgreSQL make_interval(months => m) davranışıyla özdeştir.
 */
export function getPaymentOccurrenceInMonth(
  payment: WorkspacePaymentRow,
  year: number,
  month: number,
): string | null {
  if (!payment.is_active) return null

  const step = FREQUENCY_MONTH_STEP[payment.frequency]
  if (!step) return null

  const anchor = parseIsoDate(payment.next_due_date)
  if (!anchor) return null

  const monthDiff = (year - anchor.year) * 12 + (month - anchor.month)
  if (((monthDiff % step) + step) % step !== 0) {
    return null
  }

  const clampedDay = Math.min(anchor.day, daysInMonth(year, month))
  const occurrenceIso = toIsoDate(year, month, clampedDay)

  const minDate =
    payment.start_date && payment.start_date < payment.next_due_date
      ? payment.start_date
      : payment.next_due_date

  if (occurrenceIso < minDate) {
    return null
  }

  return occurrenceIso
}

export function groupPaymentsByDateForMonth(
  payments: WorkspacePaymentRow[],
  year: number,
  month: number,
): Map<string, WorkspacePaymentRow[]> {
  const map = new Map<string, WorkspacePaymentRow[]>()

  for (const payment of payments) {
    const iso = getPaymentOccurrenceInMonth(payment, year, month)
    if (!iso) continue
    const existing = map.get(iso)
    if (existing) {
      existing.push(payment)
    } else {
      map.set(iso, [payment])
    }
  }

  for (const list of map.values()) {
    list.sort((a, b) => a.name.localeCompare(b.name, 'tr'))
  }

  return map
}
