import { useMemo, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router'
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
import { useHouseholdDetail } from '@/features/household/useHouseholds'
import { useWorkspaceStore } from '@/stores/workspaceStore'
import { getTodayIsoTR } from './constants'
import { PaymentForm } from './PaymentForm'
import type { PaymentFormValues } from './schemas'
import { useCreatePayment } from './usePayments'

export function NewPaymentPage() {
  const navigate = useNavigate()
  const [searchParams] = useSearchParams()
  const { workspaces, activeWorkspace, isLoading: workspacesLoading } =
    useWorkspaceBootstrap()
  const setActiveWorkspace = useWorkspaceStore((s) => s.setActiveWorkspace)
  const createPayment = useCreatePayment()

  const queryWorkspaceId = searchParams.get('workspaceId')
  const initialWorkspaceId = useMemo(() => {
    if (
      queryWorkspaceId &&
      workspaces.some((w) => w.id === queryWorkspaceId)
    ) {
      return queryWorkspaceId
    }
    if (activeWorkspace?.id) return activeWorkspace.id
    const personal = workspaces.find((w) => w.type === 'personal')
    return personal?.id ?? workspaces[0]?.id ?? ''
  }, [queryWorkspaceId, workspaces, activeWorkspace])

  const [selectedWorkspaceId, setSelectedWorkspaceId] = useState<string>('')
  const [serverError, setServerError] = useState<string | null>(null)

  const effectiveWorkspaceId = selectedWorkspaceId || initialWorkspaceId
  const selectedWorkspace =
    workspaces.find((w) => w.id === effectiveWorkspaceId) ?? null
  const isHousehold = selectedWorkspace?.type === 'household'

  const { data: householdDetail, isLoading: membersLoading } =
    useHouseholdDetail(isHousehold ? selectedWorkspace.id : undefined)

  const handleSubmit = async (values: PaymentFormValues) => {
    setServerError(null)
    const targetWorkspace = workspaces.find((w) => w.id === values.workspace_id)
    if (!targetWorkspace) {
      setServerError('Geçerli bir çalışma alanı seçmelisiniz.')
      return
    }

    try {
      await createPayment.mutateAsync({
        workspace_id: values.workspace_id,
        assigned_to:
          targetWorkspace.type === 'household'
            ? values.assigned_to || null
            : null,
        name: values.name,
        amount: values.amount,
        category: values.category,
        frequency: values.frequency,
        next_due_date: values.next_due_date,
        end_date: values.end_date || null,
        notes: values.notes || null,
      })
      setActiveWorkspace(values.workspace_id)
      navigate('/payments', { replace: true })
    } catch {
      setServerError(
        'Ödeme kaydedilirken bir hata oluştu. Lütfen tekrar deneyin.',
      )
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
          {workspacesLoading || !initialWorkspaceId ? (
            <p className="py-8 text-center text-sm text-muted-foreground">
              Çalışma alanları yükleniyor…
            </p>
          ) : (
            <PaymentForm
              key={initialWorkspaceId}
              mode="create"
              workspaces={workspaces}
              isHouseholdWorkspace={isHousehold}
              householdMembers={householdDetail?.members ?? []}
              membersLoading={membersLoading}
              onWorkspaceChange={(wsId) => setSelectedWorkspaceId(wsId)}
              defaultValues={{
                workspace_id: initialWorkspaceId,
                assigned_to: '',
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
          )}
        </CardContent>
      </Card>
    </section>
  )
}
