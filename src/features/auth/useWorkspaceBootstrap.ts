import { useEffect } from 'react'
import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { useWorkspaceStore } from '@/stores/workspaceStore'
import { useAuth } from './authContext'

export interface WorkspaceSummary {
  id: string
  name: string
  type: string
  owner_id: string
}

export function useWorkspaceBootstrap() {
  const { user } = useAuth()
  const activeWorkspaceId = useWorkspaceStore((s) => s.activeWorkspaceId)
  const setActiveWorkspace = useWorkspaceStore((s) => s.setActiveWorkspace)

  const query = useQuery<WorkspaceSummary[]>({
    queryKey: ['workspaces', user?.id],
    enabled: Boolean(supabase && user?.id),
    queryFn: async () => {
      if (!supabase) return []
      const { data, error } = await supabase
        .from('workspaces')
        .select('id, name, type, owner_id')
        .order('created_at', { ascending: true })
      if (error) throw error
      return data ?? []
    },
  })

  useEffect(() => {
    const workspaces = query.data
    if (!workspaces || workspaces.length === 0) return

    const hasCurrent = workspaces.some((w) => w.id === activeWorkspaceId)
    if (!hasCurrent) {
      const personal = workspaces.find((w) => w.type === 'personal')
      setActiveWorkspace((personal ?? workspaces[0]).id)
    }
  }, [query.data, activeWorkspaceId, setActiveWorkspace])

  const activeWorkspace =
    query.data?.find((w) => w.id === activeWorkspaceId) ??
    query.data?.find((w) => w.type === 'personal') ??
    null

  return {
    workspaces: query.data ?? [],
    activeWorkspace,
    isLoading: query.isLoading,
  }
}
