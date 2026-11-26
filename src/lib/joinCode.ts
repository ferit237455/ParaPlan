export const JOIN_CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'

export function normalizeJoinCode(raw: string): string {
  return raw.toUpperCase().replace(/[\s-]+/g, '')
}

export function formatJoinCode(raw: string): string {
  const clean = normalizeJoinCode(raw).slice(0, 12)
  const parts = clean.match(/.{1,4}/g)
  return parts ? parts.join('-') : ''
}
