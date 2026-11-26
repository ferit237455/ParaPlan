import { useState } from 'react'
import { useNavigate, useParams } from 'react-router'
import { ArrowLeft, Trash2 } from 'lucide-react'
import { Button } from '@/components/ui/button'
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card'
import { useWorkspaceBootstrap } from '@/features/auth/useWorkspaceBootstrap'
import { formatAmountForInput } from '@/lib/money'
import type { PaymentCategory, PaymentFrequency } from './constants'
import { PaymentForm } from './PaymentForm'
import type { PaymentFormValues } from './schemas'
import {
  useDeletePayment,
  usePayment,
  useUpdatePayment,
} from './usePayments'

export function EditPaymentPage() {
  const { id } = useParams<{ id: string }>()
  const navigate = useNavigate()
  const { activeWorkspace } = useWorkspaceBootstrap()
  const workspaceId = activeWorkspace?.id ?? null

  const { data: payment, isLoading, error } = usePayment(id)
  const updatePayment = useUpdatePayment(workspaceId)
  const deletePayment = useDeletePayment(workspaceId)

  const [serverError, setServerError] = useState<string | null>(null)
  const [confirmDelete, setConfirmDelete] = useState(false)

  const handleSubmit = async (values: PaymentFormValues) => {
    if (!payment) return
    setServerError(null)
    try {
      await updatePayment.mutateAsync({
        id: payment.id,
        name: values.name,
        amount: values.amount,
        category: values.category,
        frequency: values.frequency,
        next_due_date: values.next_due_date,
        end_date: values.end_date || null,
        notes: values.notes || null,
        is_active: values.is_active,
      })
      navigate('/payments', { replace: true })
    } catch {
      setServerError(
        'Ödeme güncellenirken bir hata oluştu. Lütfen tekrar deneyin.',
      )
    }
  }

  const handleDelete = async () => {
    if (!payment) return
    setServerError(null)
    try {
      await deletePayment.mutateAsync(payment.id)
      navigate('/payments', { replace: true })
    } catch {
      setServerError('Ödeme silinirken bir hata oluştu. Lütfen tekrar deneyin.')
    }
  }

  return (
    <section className="mx-auto max-w-2xl space-y-5">
      <div>
        <Button
          type="button"
          variant="ghost"
          onClick={() => navigate('/payments')}
          className="-ml-2 text-muted-foreground hover:text-foreground"
        >
          <ArrowLeft className="size-4" />
          Ödemelere Dön
        </Button>
      </div>

      {isLoading && (
        <Card>
          <CardContent className="py-10 text-center text-sm text-muted-foreground">
            Ödeme bilgileri yükleniyor…
          </CardContent>
        </Card>
      )}

      {!isLoading && (error || !payment) && (
        <Card>
          <CardContent className="space-y-3 py-10 text-center">
            <p className="text-sm text-destructive">
              Ödeme kaydı bulunamadı veya erişim yetkiniz yok.
            </p>
            <Button
              type="button"
              variant="outline"
              onClick={() => navigate('/payments')}
            >
              Ödemelere Dön
            </Button>
          </CardContent>
        </Card>
      )}

      {!isLoading && payment && (
        <>
          <Card>
            <CardHeader>
              <CardTitle>Ödemeyi Düzenle</CardTitle>
              <CardDescription>
                Bilgileri güncelleyebilir veya ödemeyi pasife alabilirsiniz.
              </CardDescription>
            </CardHeader>
            <CardContent>
              <PaymentForm
                mode="edit"
                existingStartDate={payment.start_date}
                defaultValues={{
                  name: payment.name,
                  amount: formatAmountForInput(String(payment.amount)),
                  category: payment.category as PaymentCategory,
                  frequency: payment.frequency as PaymentFrequency,
                  next_due_date: payment.next_due_date,
                  end_date: payment.end_date ?? '',
                  notes: payment.notes ?? '',
                  is_active: payment.is_active,
                }}
                submitLabel="Değişiklikleri Kaydet"
                isSubmitting={updatePayment.isPending}
                serverError={serverError}
                onSubmit={handleSubmit}
                onCancel={() => navigate('/payments')}
              />
            </CardContent>
          </Card>

          <Card className="border-destructive/25">
            <CardHeader>
              <CardTitle className="text-base text-destructive sm:text-lg">
                Ödemeyi Sil
              </CardTitle>
              <CardDescription>
                Bu işlem geri alınamaz. Ödeme kaydı ve varsa ilişkili
                bildirimleri kalıcı olarak silinir.
              </CardDescription>
            </CardHeader>
            <CardContent>
              {!confirmDelete ? (
                <Button
                  type="button"
                  variant="destructive"
                  onClick={() => setConfirmDelete(true)}
                  className="w-full sm:w-auto"
                >
                  <Trash2 className="size-4" />
                  Ödemeyi Sil
                </Button>
              ) : (
                <div className="space-y-3 rounded-xl border border-destructive/25 bg-destructive/8 p-4">
                  <p className="text-sm font-medium text-destructive">
                    &ldquo;{payment.name}&rdquo; ödemesini kalıcı olarak silmek
                    istediğinize emin misiniz?
                  </p>
                  <div className="flex flex-col-reverse gap-2 sm:flex-row">
                    <Button
                      type="button"
                      variant="outline"
                      onClick={() => setConfirmDelete(false)}
                      disabled={deletePayment.isPending}
                      className="w-full sm:w-auto"
                    >
                      Vazgeç
                    </Button>
                    <Button
                      type="button"
                      variant="destructive"
                      onClick={handleDelete}
                      disabled={deletePayment.isPending}
                      className="w-full sm:w-auto"
                    >
                      {deletePayment.isPending
                        ? 'Siliniyor…'
                        : 'Evet, Kalıcı Olarak Sil'}
                    </Button>
                  </div>
                </div>
              )}
            </CardContent>
          </Card>
        </>
      )}
    </section>
  )
}
