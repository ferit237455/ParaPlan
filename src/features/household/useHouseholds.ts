import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import {
  closeHousehold,
  createHousehold,
  disableJoinCode,
  fetchHouseholdDetail,
  fetchJoinCode,
  fetchMyHouseholds,
  joinHouseholdByCode,
  leaveHousehold,
  regenerateJoinCode,
  removeMember,
  renameHousehold,
  setMemberRole,
  transferOwnership,
} from './api'

const NON_RETRYABLE_PG_CODES = new Set(['42501', 'P0002', '22P02'])

function shouldRetryHouseholdQuery(
  failureCount: number,
  error: Error,
): boolean {
  const code =
    'code' in error ? String((error as { code?: unknown }).code ?? '') : ''
  if (NON_RETRYABLE_PG_CODES.has(code)) {
    return false
  }
  return failureCount < 3
}

export function useMyHouseholds(enabled: boolean) {
  return useQuery({
    queryKey: ['households'],
    enabled,
    queryFn: fetchMyHouseholds,
  })
}

export function useHouseholdDetail(workspaceId: string | undefined) {
  return useQuery({
    queryKey: ['household', workspaceId],
    enabled: Boolean(workspaceId),
    retry: shouldRetryHouseholdQuery,
    queryFn: () => fetchHouseholdDetail(workspaceId!),
  })
}

export function useJoinCode(workspaceId: string | undefined, enabled: boolean) {
  return useQuery({
    queryKey: ['household', workspaceId, 'joinCode'],
    enabled: Boolean(workspaceId) && enabled,
    retry: shouldRetryHouseholdQuery,
    queryFn: () => fetchJoinCode(workspaceId!),
  })
}

export function useCreateHousehold() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (name: string) => createHousehold(name),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['households'] })
      queryClient.invalidateQueries({ queryKey: ['workspaces'] })
    },
  })
}

export function useJoinHouseholdByCode() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (code: string) => joinHouseholdByCode(code),
    onSuccess: (result) => {
      if (result.status === 'joined' || result.status === 'already_member') {
        queryClient.invalidateQueries({ queryKey: ['households'] })
        queryClient.invalidateQueries({ queryKey: ['workspaces'] })
        queryClient.invalidateQueries({ queryKey: ['notifications'] })
      }
    },
  })
}

export function useRegenerateJoinCode(workspaceId: string | undefined) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: () => regenerateJoinCode(workspaceId!),
    onSuccess: (newCode) => {
      queryClient.setQueryData(['household', workspaceId, 'joinCode'], newCode)
    },
  })
}

export function useDisableJoinCode(workspaceId: string | undefined) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: () => disableJoinCode(workspaceId!),
    onSuccess: () => {
      queryClient.setQueryData(['household', workspaceId, 'joinCode'], null)
    },
  })
}

export function useRenameHousehold(workspaceId: string | undefined) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (name: string) => renameHousehold(workspaceId!, name),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['household', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['households'] })
      queryClient.invalidateQueries({ queryKey: ['workspaces'] })
    },
  })
}

export function useLeaveHousehold() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (workspaceId: string) => leaveHousehold(workspaceId),
    onSuccess: (_data, workspaceId) => {
      queryClient.removeQueries({ queryKey: ['household', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['households'] })
      queryClient.invalidateQueries({ queryKey: ['workspaces'] })
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}

export function useRemoveMember(workspaceId: string | undefined) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (targetUserId: string) =>
      removeMember(workspaceId!, targetUserId),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['household', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['households'] })
      queryClient.invalidateQueries({ queryKey: ['payments', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}

export function useSetMemberRole(workspaceId: string | undefined) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: ({
      targetUserId,
      role,
    }: {
      targetUserId: string
      role: 'admin' | 'member'
    }) => setMemberRole(workspaceId!, targetUserId, role),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['household', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['households'] })
    },
  })
}

export function useTransferOwnership(workspaceId: string | undefined) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (newOwnerId: string) =>
      transferOwnership(workspaceId!, newOwnerId),
    onSuccess: () => {
      queryClient.removeQueries({
        queryKey: ['household', workspaceId, 'joinCode'],
      })
      queryClient.invalidateQueries({ queryKey: ['household', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['households'] })
      queryClient.invalidateQueries({ queryKey: ['workspaces'] })
    },
  })
}

export function useCloseHousehold() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (workspaceId: string) => closeHousehold(workspaceId),
    onSuccess: (_data, workspaceId) => {
      queryClient.removeQueries({ queryKey: ['household', workspaceId] })
      queryClient.invalidateQueries({ queryKey: ['households'] })
      queryClient.invalidateQueries({ queryKey: ['workspaces'] })
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}
