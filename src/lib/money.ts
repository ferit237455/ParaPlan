import Decimal from 'decimal.js-light'

export const CURRENCY = 'TRY' as const

const tryFormatter = new Intl.NumberFormat('tr-TR', {
  style: 'currency',
  currency: CURRENCY,
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
})

export function formatTRY(amount: string | number): string {
  const numeric = new Decimal(amount).toNumber()
  return tryFormatter.format(numeric)
}
