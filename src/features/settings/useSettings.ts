import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import {
  changeMyPassword,
  fetchMyProfile,
  updateMyProfileName,
} from './api'

export function useMyProfile(userId: string | undefined) {
  return useQuery({
    queryKey: ['profile', userId],
    enabled: Boolean(userId),
    queryFn: () => fetchMyProfile(userId!),
  })
}

export function useUpdateProfileName(userId: string | undefined) {
  const queryClient = useQueryClient()
  return useMutation({
    mutationFn: (fullName: string) => {
      if (!userId) {
        throw new Error('Oturum bilgisi bulunamadı.')
      }
      return updateMyProfileName(userId, fullName)
    },
    onSuccess: (updated) => {
      queryClient.setQueryData(['profile', userId], updated)
      // Hane üye listeleri ve sorumlu üye adlarını güncel tut
      queryClient.invalidateQueries({ queryKey: ['household'] })
      queryClient.invalidateQueries({ queryKey: ['households'] })
    },
  })
}

export function useChangePassword() {
  return useMutation({
    mutationFn: ({
      email,
      currentPassword,
      newPassword,
    }: {
      email: string
      currentPassword: string
      newPassword: string
    }) => changeMyPassword(email, currentPassword, newPassword),
  })
}
