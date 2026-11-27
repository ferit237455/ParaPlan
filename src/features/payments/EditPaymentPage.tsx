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
import { useAuth } from '@/features/auth/authContext'
import { useWorkspaceBootstrap } from '@/features/auth/useWorkspaceBootstrap'
import { useHouseholdDetail } from '@/features/household/useHouseholds'
import { formatAmountForInput, formatTRY } from '@/lib/money'
import {
  CATEGORY_LABELS,
  formatDateTR,
  FREQUENCY_LABELS,
  type PaymentCategory,
  type PaymentFrequency,
} from './constants'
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
  const { user } = useAuth()
  const { workspaces } = useWorkspaceBootstrap()

  const { data: payment, isLoading, error } = usePayment(id)
  const paymentWorkspace =
    workspaces.find((w) => w.id === payment?.workspace_id) ?? null
  const isHousehold = paymentWorkspace?.type === 'household'
  const targetWorkspaceId = payment?.workspace_id ?? null

  const { data: householdDetail, isLoading: membersLoading } =
    useHouseholdDetail(isHousehold && targetWorkspaceId ? targetWorkspaceId : undefined)

  const updatePayment = useUpdatePayment(targetWorkspaceId)
  const deletePayment = useDeletePayment(targetWorkspaceId)

  const [serverError, setServerError] = useState<string | null>(null)
  const [confirmDelete, setConfirmDelete] = useState(false)

  const canManage = !isHousehold
    ? true
    : payment?.created_by === user?.id ||
      householdDetail?.my_role === 'owner' ||
      householdDetail?.my_role === 'admin'

  const readOnlyWorkspace = paymentWorkspace
    ? {
        label:
          paymentWorkspace.type === 'personal'
            ? 'Kişisel Alan'
            : paymentWorkspace.name,
        isHousehold,
      }
    : undefined

  const handleSubmit = async (values: PaymentFormValues) => {
    if (!payment || !canManage) return
    setServerError(null)
    try {
      await updatePayment.mutateAsync({
        id: payment.id,
        assigned_to: isHousehold ? values.assigned_to || null : null,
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
    if (!payment || !canManage) return
    setServerError(null)
    try {
      await deletePayment.mutateAsync(payment.id)
      navigate('/payments', { replace: true })
    } catch {
      setServerError(
        'Ödeme silinirken bir hata oluştu. Lütfen tekrar deneyin.',
      )
    }
  }

  const assignedMemberName = payment?.assigned_to
    ? (householdDetail?.members.find((m) => m.user_id === payment.assigned_to)
        ?.full_name ?? 'Hane Üyesi')
    : 'Ortak (Atanmamış)'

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

      {(isLoading || (isHousehold && membersLoading)) && (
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

      {!isLoading && !(isHousehold && membersLoading) && payment && !canManage && (
        <Card>
          <CardHeader>
            <CardTitle>{payment.name}</CardTitle>
            <CardDescription>
              Bu hane ödemesini yalnızca oluşturan üye, yöneticiler veya hane
              sahibi düzenleyebilir ya da silebilir.
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-3 text-sm">
            {readOnlyWorkspace && (
              <div className="flex items-center justify-between gap-2 border-b border-border pb-2.5">
                <span className="text-muted-foreground">Çalışma Alanı</span>
                <span className="font-medium text-foreground">
                  {readOnlyWorkspace.label}
                </span>
              </div>
            )}
            <div className="flex items-center justify-between gap-2 border-b border-border pb-2.5">
              <span className="text-muted-foreground">Tutar</span>
              <span className="font-semibold tabular-nums text-foreground">
                {formatTRY(String(payment.amount))}
              </span>
            </div>
            <div className="flex items-center justify-between gap-2 border-b border-border pb-2.5">
              <span className="text-muted-foreground">Kategori / Sıklık</span>
              <span className="font-medium text-foreground">
                {CATEGORY_LABELS[payment.category] ?? payment.category} ·{' '}
                {FREQUENCY_LABELS[payment.frequency] ?? payment.frequency}
              </span>
            </div>
            <div className="flex items-center justify-between gap-2 border-b border-border pb-2.5">
              <span className="text-muted-foreground">Sorumlu Üye</span>
              <span className="font-medium text-foreground">
                {assignedMemberName}
              </span>
            </div>
            <div className="flex items-center justify-between gap-2">
              <span className="text-muted-foreground">Yenileme Tarihi</span>
              <span className="font-medium text-foreground">
                {formatDateTR(payment.next_due_date)}
              </span>
            </div>
          </CardContent>
        </Card>
      )}

      {!isLoading && !(isHousehold && membersLoading) && payment && canManage && (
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
                key={`${payment.id}-${payment.updated_at}`}
                mode="edit"
                existingStartDate={payment.start_date}
                readOnlyWorkspace={readOnlyWorkspace}
                isHouseholdWorkspace={isHousehold}
                householdMembers={householdDetail?.members ?? []}
                membersLoading={membersLoading}
                defaultValues={{
                  workspace_id: payment.workspace_id,
                  assigned_to: payment.assigned_to ?? '',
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
