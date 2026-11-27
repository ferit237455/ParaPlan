import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import {
  createPayment,
  deletePayment,
  fetchPaymentById,
  fetchWorkspacePayments,
  togglePaymentActive,
  updatePayment,
  type CreatePaymentInput,
  type UpdatePaymentInput,
} from './api'

export function useWorkspacePayments(workspaceId: string | null) {
  return useQuery({
    queryKey: ['payments', workspaceId],
    enabled: Boolean(workspaceId),
    queryFn: () => fetchWorkspacePayments(workspaceId!),
  })
}

export function usePayment(paymentId: string | undefined) {
  return useQuery({
    queryKey: ['payment', paymentId],
    enabled: Boolean(paymentId),
    queryFn: () => fetchPaymentById(paymentId!),
  })
}

export function useCreatePayment() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (input: CreatePaymentInput) => createPayment(input),
    onSuccess: (created) => {
      queryClient.invalidateQueries({
        queryKey: ['payments', created.workspace_id],
      })
      queryClient.invalidateQueries({
        queryKey: ['dashboard', created.workspace_id],
      })
      queryClient.invalidateQueries({
        queryKey: ['household', created.workspace_id],
      })
      queryClient.invalidateQueries({ queryKey: ['households'] })
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}

export function useUpdatePayment(workspaceId: string | null) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (input: UpdatePaymentInput) => updatePayment(input),
    onSuccess: (updated) => {
      const targetWs = updated.workspace_id ?? workspaceId
      queryClient.invalidateQueries({ queryKey: ['payments', targetWs] })
      queryClient.invalidateQueries({ queryKey: ['payment', updated.id] })
      queryClient.invalidateQueries({ queryKey: ['dashboard', targetWs] })
      queryClient.invalidateQueries({ queryKey: ['household', targetWs] })
      queryClient.invalidateQueries({ queryKey: ['households'] })
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}

export function useTogglePaymentActive(workspaceId: string | null) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: ({ id, isActive }: { id: string; isActive: boolean }) =>
      togglePaymentActive(id, isActive),
    onSuccess: (updated) => {
      const targetWs = updated.workspace_id ?? workspaceId
      queryClient.invalidateQueries({ queryKey: ['payments', targetWs] })
      queryClient.invalidateQueries({ queryKey: ['payment', updated.id] })
      queryClient.invalidateQueries({ queryKey: ['dashboard', targetWs] })
      queryClient.invalidateQueries({ queryKey: ['household', targetWs] })
      queryClient.invalidateQueries({ queryKey: ['households'] })
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}

export function useDeletePayment(workspaceId: string | null) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (paymentId: string) => deletePayment(paymentId),
    onSuccess: (_data, paymentId) => {
      queryClient.invalidateQueries({ queryKey: ['payments', workspaceId] })
      queryClient.removeQueries({ queryKey: ['payment', paymentId] })
      queryClient.invalidateQueries({ queryKey: ['dashboard', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['household', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['households'] })
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}
