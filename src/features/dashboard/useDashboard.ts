import { useQuery } from '@tanstack/react-query'
import { fetchWorkspaceDashboard } from './api'

export function useWorkspaceDashboard(workspaceId: string | null) {
  return useQuery({
    queryKey: ['dashboard', workspaceId],
    enabled: Boolean(workspaceId),
    queryFn: () => fetchWorkspaceDashboard(workspaceId!),
  })
}
