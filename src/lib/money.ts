import Decimal from 'decimal.js-light'

export const CURRENCY = 'TRY' as const

export const AMOUNT_INPUT_REGEX = /^\d{1,10}([.,]\d{1,2})?$/

/**
 * Veritabanından gelen numeric string tutarı (veya Decimal girdisini)
 * JavaScript float (Number) dönüşümü yapmadan Türkçe TRY biçimine çevirir.
 * Örn: "1250.5" -> "1.250,50 ₺", "0" -> "0,00 ₺"
 */
export function formatTRY(amount: string): string {
  const cleaned = amount.trim().replace(',', '.')
  const dec = new Decimal(cleaned)
  const fixed = dec.toFixed(2)
  const isNegative = fixed.startsWith('-')
  const unsigned = isNegative ? fixed.slice(1) : fixed
  const [intPart, fracPart] = unsigned.split('.')
  const grouped = intPart.replace(/\B(?=(\d{3})+(?!\d))/g, '.')
  return `${isNegative ? '-' : ''}${grouped},${fracPart} ₺`
}

/**
 * Form girdisini (örn. "249,90" veya "0") PostgreSQL numeric(12,2) için
 * noktalı iki ondalıklı string'e dönüştürür ("249.90", "0.00").
 */
export function normalizeAmountForDb(raw: string): string {
  const cleaned = raw.trim().replace(',', '.')
  return new Decimal(cleaned).toFixed(2)
}

/**
 * Veritabanından gelen "249.90" stringini Türkçe form girdisine ("249,90") çevirir.
 */
export function formatAmountForInput(amount: string): string {
  const cleaned = amount.trim().replace(',', '.')
  return new Decimal(cleaned).toFixed(2).replace('.', ',')
}

/**
 * Tutarın sıfır (ücretsiz) olup olmadığını float kullanmadan kontrol eder.
 */
export function isZeroAmount(amount: string): boolean {
  return new Decimal(amount.trim().replace(',', '.')).eq(0)
}
