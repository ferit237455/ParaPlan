import { z } from 'zod'
import { normalizeJoinCode } from '@/lib/joinCode'

export type HouseholdRole = 'owner' | 'admin' | 'member'

export const ROLE_LABELS: Record<HouseholdRole, string> = {
  owner: 'Sahip',
  admin: 'Yönetici',
  member: 'Üye',
}

export const householdNameSchema = z.object({
  name: z
    .string()
    .trim()
    .min(1, 'Hane adı zorunludur.')
    .max(60, 'Hane adı en fazla 60 karakter olabilir.'),
})

export type HouseholdNameFormValues = z.infer<typeof householdNameSchema>

const JOIN_CODE_REGEX = /^[A-HJKMNP-Z2-9]{12}$/

export const joinCodeSchema = z.object({
  code: z
    .string()
    .trim()
    .refine(
      (raw) => JOIN_CODE_REGEX.test(normalizeJoinCode(raw)),
      'Geçerli bir 12 karakterli katılım kodu girin (XXXX-XXXX-XXXX).',
    ),
})

export type JoinCodeFormValues = z.infer<typeof joinCodeSchema>
