export const PAYMENT_CATEGORIES = [
  { value: 'streaming', label: 'Dijital Yayın' },
  { value: 'utilities', label: 'Faturalar' },
  { value: 'rent', label: 'Kira' },
  { value: 'subscription', label: 'Abonelik' },
  { value: 'insurance', label: 'Sigorta' },
  { value: 'education', label: 'Eğitim' },
  { value: 'health', label: 'Sağlık' },
  { value: 'transport', label: 'Ulaşım' },
  { value: 'other', label: 'Diğer' },
] as const

export type PaymentCategory = (typeof PAYMENT_CATEGORIES)[number]['value']

export const PAYMENT_FREQUENCIES = [
  { value: 'monthly', label: 'Aylık' },
  { value: 'quarterly', label: '3 Aylık' },
  { value: 'semi_annual', label: '6 Aylık' },
  { value: 'annual', label: 'Yıllık' },
] as const

export type PaymentFrequency = (typeof PAYMENT_FREQUENCIES)[number]['value']

export const CATEGORY_LABELS: Record<string, string> = Object.fromEntries(
  PAYMENT_CATEGORIES.map((item) => [item.value, item.label]),
)

export const FREQUENCY_LABELS: Record<string, string> = Object.fromEntries(
  PAYMENT_FREQUENCIES.map((item) => [item.value, item.label]),
)

const trDateFormatter = new Intl.DateTimeFormat('tr-TR', {
  day: 'numeric',
  month: 'short',
  year: 'numeric',
})

export function formatDateTR(isoDate: string): string {
  const [y, m, d] = isoDate.split('-').map(Number)
  if (!y || !m || !d) return isoDate
  return trDateFormatter.format(new Date(y, m - 1, d))
}

export function getTodayIsoTR(): string {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Europe/Istanbul',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date())
  const year = parts.find((p) => p.type === 'year')?.value ?? ''
  const month = parts.find((p) => p.type === 'month')?.value ?? ''
  const day = parts.find((p) => p.type === 'day')?.value ?? ''
  return `${year}-${month}-${day}`
}
