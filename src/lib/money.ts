import Decimal from 'decimal.js-light'

export const CURRENCY = 'TRY' as const

export const AMOUNT_INPUT_REGEX = /^\d{1,10}([.,]\d{1,2})?$/

export const INVALID_AMOUNT_FALLBACK = '—'

/**
 * Veritabanından gelen numeric string tutarı (veya Decimal girdisini)
 * JavaScript float (Number) dönüşümü yapmadan Türkçe TRY biçimine çevirir.
 * Örn: "1250.5" -> "1.250,50 ₺", "0" -> "0,00 ₺"
 * Bozuk veya beklenmeyen girdilerde uygulamayı çökertmeden güvenli fallback döner.
 */
export function formatTRY(amount: string | null | undefined): string {
  if (typeof amount !== 'string') {
    return INVALID_AMOUNT_FALLBACK
  }

  const cleaned = amount.trim().replace(',', '.')
  if (!cleaned) {
    return INVALID_AMOUNT_FALLBACK
  }

  try {
    const dec = new Decimal(cleaned)
    const fixed = dec.toFixed(2)
    if (!/^-?\d+\.\d{2}$/.test(fixed)) {
      return INVALID_AMOUNT_FALLBACK
    }
    const isNegative = fixed.startsWith('-')
    const unsigned = isNegative ? fixed.slice(1) : fixed
    const [intPart, fracPart] = unsigned.split('.')
    const grouped = intPart.replace(/\B(?=(\d{3})+(?!\d))/g, '.')
    return `${isNegative ? '-' : ''}${grouped},${fracPart} ₺`
  } catch {
    return INVALID_AMOUNT_FALLBACK
  }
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
export function isZeroAmount(amount: string | null | undefined): boolean {
  if (typeof amount !== 'string') return false
  const cleaned = amount.trim().replace(',', '.')
  if (!cleaned) return false
  try {
    return new Decimal(cleaned).eq(0)
  } catch {
    return false
  }
}
