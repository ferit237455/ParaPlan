import { useMemo } from 'react'
import { useForm } from 'react-hook-form'
import { zodResolver } from '@hookform/resolvers/zod'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { cn } from '@/lib/utils'
import {
  formatDateTR,
  PAYMENT_CATEGORIES,
  PAYMENT_FREQUENCIES,
} from './constants'
import { createPaymentSchema, type PaymentFormValues } from './schemas'

interface PaymentFormProps {
  mode: 'create' | 'edit'
  defaultValues: PaymentFormValues
  existingStartDate?: string
  submitLabel: string
  isSubmitting: boolean
  serverError: string | null
  onSubmit: (values: PaymentFormValues) => Promise<void> | void
  onCancel: () => void
}

const selectClassName =
  'flex h-11 w-full rounded-lg border border-input bg-card px-3.5 py-2 text-sm text-foreground shadow-xs transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring/40 focus-visible:border-primary disabled:cursor-not-allowed disabled:opacity-50'

export function PaymentForm({
  mode,
  defaultValues,
  existingStartDate,
  submitLabel,
  isSubmitting,
  serverError,
  onSubmit,
  onCancel,
}: PaymentFormProps) {
  const schema = useMemo(
    () => createPaymentSchema(mode === 'edit' ? existingStartDate : undefined),
    [mode, existingStartDate],
  )

  const {
    register,
    handleSubmit,
    watch,
    setValue,
    formState: { errors },
  } = useForm<PaymentFormValues>({
    resolver: zodResolver(schema),
    defaultValues,
  })

  const isActive = watch('is_active')

  return (
    <form onSubmit={handleSubmit(onSubmit)} noValidate className="space-y-5">
      {serverError && (
        <div
          role="alert"
          className="rounded-lg border border-destructive/25 bg-destructive/8 px-3.5 py-2.5 text-sm text-destructive"
        >
          {serverError}
        </div>
      )}

      <div className="space-y-1.5">
        <Label htmlFor="payment-name">Ödeme Adı</Label>
        <Input
          id="payment-name"
          placeholder="Örn. Netflix, Ev İnterneti, Spotify Deneme"
          maxLength={80}
          aria-invalid={Boolean(errors.name)}
          {...register('name')}
        />
        {errors.name && (
          <p className="text-xs text-destructive">{errors.name.message}</p>
        )}
      </div>

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <div className="space-y-1.5">
          <Label htmlFor="payment-amount">Tutar (₺)</Label>
          <Input
            id="payment-amount"
            inputMode="decimal"
            placeholder="0,00"
            aria-invalid={Boolean(errors.amount)}
            {...register('amount')}
          />
          <p className="text-xs text-muted-foreground">
            Ücretsiz deneme veya abonelik için 0 girebilirsiniz.
          </p>
          {errors.amount && (
            <p className="text-xs text-destructive">{errors.amount.message}</p>
          )}
        </div>

        <div className="space-y-1.5">
          <Label htmlFor="payment-frequency">Sıklık</Label>
          <select
            id="payment-frequency"
            className={selectClassName}
            aria-invalid={Boolean(errors.frequency)}
            {...register('frequency')}
          >
            {PAYMENT_FREQUENCIES.map((freq) => (
              <option key={freq.value} value={freq.value}>
                {freq.label}
              </option>
            ))}
          </select>
          {errors.frequency && (
            <p className="text-xs text-destructive">
              {errors.frequency.message}
            </p>
          )}
        </div>
      </div>

      <div className="space-y-1.5">
        <Label htmlFor="payment-category">Kategori</Label>
        <select
          id="payment-category"
          className={selectClassName}
          aria-invalid={Boolean(errors.category)}
          {...register('category')}
        >
          {PAYMENT_CATEGORIES.map((cat) => (
            <option key={cat.value} value={cat.value}>
              {cat.label}
            </option>
          ))}
        </select>
        {errors.category && (
          <p className="text-xs text-destructive">{errors.category.message}</p>
        )}
      </div>

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <div className="space-y-1.5">
          <Label htmlFor="payment-next-due">İlk ödeme / Yenileme tarihi</Label>
          <Input
            id="payment-next-due"
            type="date"
            aria-invalid={Boolean(errors.next_due_date)}
            {...register('next_due_date')}
          />
          <p className="text-xs text-muted-foreground">
            Ödemenin başlayacağı veya bir sonraki kez yenileneceği tarih.
          </p>
          {errors.next_due_date && (
            <p className="text-xs text-destructive">
              {errors.next_due_date.message}
            </p>
          )}
        </div>

        <div className="space-y-1.5">
          <Label htmlFor="payment-end-date">
            Abonelik bitiş tarihi (isteğe bağlı)
          </Label>
          <Input
            id="payment-end-date"
            type="date"
            aria-invalid={Boolean(errors.end_date)}
            {...register('end_date')}
          />
          <p className="text-xs text-muted-foreground">
            Ücretsiz deneme veya geçici abonelik sona erecekse doldurun.
          </p>
          {mode === 'edit' && existingStartDate && (
            <p className="text-[11px] text-muted-foreground">
              Başlangıç tarihi: {formatDateTR(existingStartDate)}
            </p>
          )}
          {errors.end_date && (
            <p className="text-xs text-destructive">
              {errors.end_date.message}
            </p>
          )}
        </div>
      </div>

      <div className="space-y-1.5">
        <Label htmlFor="payment-notes">Açıklama (isteğe bağlı)</Label>
        <textarea
          id="payment-notes"
          rows={3}
          maxLength={500}
          placeholder="Kısa bir not ekleyebilirsiniz..."
          className="flex w-full rounded-lg border border-input bg-card px-3.5 py-2.5 text-sm text-foreground shadow-xs transition-colors placeholder:text-muted-foreground/75 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring/40 focus-visible:border-primary disabled:cursor-not-allowed disabled:opacity-50"
          {...register('notes')}
        />
        {errors.notes && (
          <p className="text-xs text-destructive">{errors.notes.message}</p>
        )}
      </div>

      {mode === 'edit' && (
        <div className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-border bg-secondary/50 px-4 py-3">
          <div className="space-y-0.5">
            <p className="text-sm font-medium text-foreground">Ödeme durumu</p>
            <p className="text-xs text-muted-foreground">
              Pasif ödemeler aylık/yıllık tahmini maliyete dahil edilmez.
            </p>
          </div>
          <button
            type="button"
            role="switch"
            aria-checked={isActive}
            onClick={() => setValue('is_active', !isActive)}
            className={cn(
              'inline-flex h-11 min-w-28 items-center justify-center rounded-lg px-3.5 text-sm font-medium transition-colors cursor-pointer',
              isActive
                ? 'bg-primary text-primary-foreground'
                : 'border border-border bg-card text-muted-foreground hover:text-foreground',
            )}
          >
            {isActive ? 'Aktif' : 'Pasif'}
          </button>
        </div>
      )}

      <div className="flex flex-col-reverse gap-2.5 pt-2 sm:flex-row sm:justify-end">
        <Button
          type="button"
          variant="outline"
          onClick={onCancel}
          disabled={isSubmitting}
          className="w-full sm:w-auto"
        >
          İptal
        </Button>
        <Button
          type="submit"
          disabled={isSubmitting}
          className="w-full sm:w-auto"
        >
          {isSubmitting ? 'Kaydediliyor…' : submitLabel}
        </Button>
      </div>
    </form>
  )
}
