import { z } from 'zod'

export const profileNameSchema = z.object({
  fullName: z
    .string()
    .trim()
    .min(2, 'Ad soyad en az 2 karakter olmalıdır.')
    .max(100, 'Ad soyad en fazla 100 karakter olabilir.'),
})

export type ProfileNameFormValues = z.infer<typeof profileNameSchema>

export const changePasswordSchema = z
  .object({
    currentPassword: z.string().min(1, 'Mevcut şifrenizi girin.'),
    newPassword: z
      .string()
      .min(6, 'Yeni şifre en az 6 karakter olmalıdır.'),
    confirmPassword: z.string().min(1, 'Yeni şifre tekrarını girin.'),
  })
  .superRefine((values, ctx) => {
    if (
      values.currentPassword.length > 0 &&
      values.newPassword === values.currentPassword
    ) {
      ctx.addIssue({
        code: 'custom',
        path: ['newPassword'],
        message: 'Yeni şifre mevcut şifreyle aynı olamaz.',
      })
    }
    if (values.newPassword !== values.confirmPassword) {
      ctx.addIssue({
        code: 'custom',
        path: ['confirmPassword'],
        message: 'Yeni şifreler birbiriyle eşleşmiyor.',
      })
    }
  })

export type ChangePasswordFormValues = z.infer<typeof changePasswordSchema>
