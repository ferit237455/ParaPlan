import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import {
  fetchNotifications,
  markAllNotificationsRead,
  markNotificationRead,
  syncMyNotifications,
} from './api'

const FIFTEEN_MINUTES_MS = 15 * 60 * 1000

export function useNotificationSync(enabled: boolean) {
  return useQuery({
    queryKey: ['notifications', 'unreadCount'],
    enabled,
    queryFn: syncMyNotifications,
    staleTime: 60_000,
    refetchOnWindowFocus: true,
    refetchInterval: FIFTEEN_MINUTES_MS,
  })
}

export function useNotificationsList(enabled: boolean) {
  return useQuery({
    queryKey: ['notifications', 'list'],
    enabled,
    queryFn: async () => {
      await syncMyNotifications()
      return fetchNotifications()
    },
    staleTime: 30_000,
    refetchOnWindowFocus: true,
  })
}

export function useMarkNotificationRead() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (notificationId: string) => markNotificationRead(notificationId),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}

export function useMarkAllNotificationsRead() {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: markAllNotificationsRead,
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['notifications'] })
    },
  })
}
