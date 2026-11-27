import { z } from 'zod'
import { AMOUNT_INPUT_REGEX } from '@/lib/money'

const categoryValues = [
  'streaming',
  'utilities',
  'insurance',
  'rent',
  'subscription',
  'education',
  'health',
  'transport',
  'other',
] as const

const frequencyValues = [
  'monthly',
  'quarterly',
  'semi_annual',
  'annual',
] as const

const ISO_DATE_REGEX = /^\d{4}-\d{2}-\d{2}$/

export function createPaymentSchema(existingStartDate?: string) {
  return z
    .object({
      workspace_id: z.string().min(1, 'Çalışma alanı seçimi zorunludur.'),
      assigned_to: z.string(),
      name: z
        .string()
        .trim()
        .min(1, 'Ödeme adı zorunludur.')
        .max(80, 'Ödeme adı en fazla 80 karakter olabilir.'),
      amount: z
        .string()
        .trim()
        .min(1, 'Tutar zorunludur.')
        .regex(
          AMOUNT_INPUT_REGEX,
          'Geçerli bir tutar girin (örn. 0 veya 249,90).',
        ),
      category: z.enum(categoryValues, {
        error: 'Geçerli bir kategori seçin.',
      }),
      frequency: z.enum(frequencyValues, {
        error: 'Geçerli bir sıklık seçin.',
      }),
      next_due_date: z
        .string()
        .regex(ISO_DATE_REGEX, 'Geçerli bir tarih seçin.'),
      end_date: z
        .string()
        .trim()
        .refine((val) => val === '' || ISO_DATE_REGEX.test(val), {
          message: 'Geçerli bir bitiş tarihi seçin.',
        }),
      notes: z
        .string()
        .trim()
        .max(500, 'Açıklama en fazla 500 karakter olabilir.'),
      is_active: z.boolean(),
    })
    .superRefine((values, ctx) => {
      if (!values.end_date) return
      const minDate = existingStartDate ?? values.next_due_date
      if (values.end_date < minDate) {
        ctx.addIssue({
          code: 'custom',
          path: ['end_date'],
          message: existingStartDate
            ? 'Bitiş tarihi, ödemenin başlangıç tarihinden önce olamaz.'
            : 'Abonelik bitiş tarihi, ilk ödeme / yenileme tarihinden önce olamaz.',
        })
      }
    })
}

export type PaymentFormValues = z.infer<ReturnType<typeof createPaymentSchema>>
