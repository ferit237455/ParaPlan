import { useState } from 'react'
import { useNavigate } from 'react-router'
import { ArrowLeft } from 'lucide-react'
import { Button } from '@/components/ui/button'
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card'
import { useWorkspaceBootstrap } from '@/features/auth/useWorkspaceBootstrap'
import { getTodayIsoTR } from './constants'
import { PaymentForm } from './PaymentForm'
import type { PaymentFormValues } from './schemas'
import { useCreatePayment } from './usePayments'

export function NewPaymentPage() {
  const navigate = useNavigate()
  const { activeWorkspace } = useWorkspaceBootstrap()
  const workspaceId = activeWorkspace?.id ?? null
  const createPayment = useCreatePayment(workspaceId)
  const [serverError, setServerError] = useState<string | null>(null)

  const handleSubmit = async (values: PaymentFormValues) => {
    setServerError(null)
    try {
      await createPayment.mutateAsync({
        name: values.name,
        amount: values.amount,
        category: values.category,
        frequency: values.frequency,
        next_due_date: values.next_due_date,
        end_date: values.end_date || null,
        notes: values.notes || null,
      })
      navigate('/payments', { replace: true })
    } catch {
      setServerError('Ödeme kaydedilirken bir hata oluştu. Lütfen tekrar deneyin.')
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

      <Card>
        <CardHeader>
          <CardTitle>Yeni Ödeme Ekle</CardTitle>
          <CardDescription>
            Düzenli bir ödemeyi veya ücretsiz deneme aboneliğini ekleyin.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <PaymentForm
            mode="create"
            defaultValues={{
              name: '',
              amount: '',
              category: 'subscription',
              frequency: 'monthly',
              next_due_date: getTodayIsoTR(),
              end_date: '',
              notes: '',
              is_active: true,
            }}
            submitLabel="Ödemeyi Kaydet"
            isSubmitting={createPayment.isPending}
            serverError={serverError}
            onSubmit={handleSubmit}
            onCancel={() => navigate('/payments')}
          />
        </CardContent>
      </Card>
    </section>
  )
}
