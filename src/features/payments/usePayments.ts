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

export function useCreatePayment(workspaceId: string | null) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (input: Omit<CreatePaymentInput, 'workspace_id'>) => {
      if (!workspaceId) {
        throw new Error('Aktif çalışma alanı bulunamadı.')
      }
      return createPayment({ ...input, workspace_id: workspaceId })
    },
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['payments', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['dashboard', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}

export function useUpdatePayment(workspaceId: string | null) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (input: UpdatePaymentInput) => updatePayment(input),
    onSuccess: (updated) => {
      queryClient.invalidateQueries({ queryKey: ['payments', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['payment', updated.id] })
      queryClient.invalidateQueries({ queryKey: ['dashboard', workspaceId] })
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
      queryClient.invalidateQueries({ queryKey: ['payments', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['payment', updated.id] })
      queryClient.invalidateQueries({ queryKey: ['dashboard', workspaceId] })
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
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}
