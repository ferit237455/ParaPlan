import { formatDateTR, getTodayIsoTR } from '@/features/payments/constants'
import type { NotificationKind } from './api'

function diffIsoDays(fromIso: string, toIso: string): number {
  const [fy, fm, fd] = fromIso.split('-').map(Number)
  const [ty, tm, td] = toIso.split('-').map(Number)
  if (!fy || !fm || !fd || !ty || !tm || !td) return 0
  const fromUtc = Date.UTC(fy, fm - 1, fd)
  const toUtc = Date.UTC(ty, tm - 1, td)
  return Math.round((toUtc - fromUtc) / 86_400_000)
}

export interface NotificationCopy {
  badge: string
  message: string
}

export function getNotificationCopy(
  kind: NotificationKind,
  dueDate: string,
  todayIso: string = getTodayIsoTR(),
): NotificationCopy {
  const formattedDate = formatDateTR(dueDate)

  if (kind === 'ending_soon') {
    const remaining = diffIsoDays(todayIso, dueDate)
    if (remaining === 1) {
      return {
        badge: 'Bitiş Tarihi Yaklaşıyor',
        message: `Belirlediğiniz bitiş tarihi yarın (${formattedDate}). İptal ettiyseniz ödemeyi pasife alabilirsiniz.`,
      }
    }
    if (remaining > 1) {
      return {
        badge: 'Bitiş Tarihi Yaklaşıyor',
        message: `Belirlediğiniz bitiş tarihine ${remaining} gün kaldı (${formattedDate}). Aboneliğinizi kontrol etmeyi unutmayın.`,
      }
    }
    if (remaining === 0) {
      return {
        badge: 'Bitiş Tarihi Bugün',
        message: `Belirlediğiniz bitiş tarihi bugün (${formattedDate}). İptal ettiyseniz ödemeyi pasife alabilirsiniz.`,
      }
    }
    const pastDays = Math.abs(remaining)
    return {
      badge: 'Bitiş Tarihi Geçti',
      message: `Belirlediğiniz bitiş tarihi ${pastDays} gün önceydi (${formattedDate}). Aboneliği iptal ettiyseniz pasife alabilirsiniz.`,
    }
  }

  if (kind === 'ending_today') {
    const pastDays = diffIsoDays(dueDate, todayIso)
    if (pastDays <= 0) {
      return {
        badge: 'Bitiş Tarihi Bugün',
        message: `Belirlediğiniz bitiş tarihi bugün (${formattedDate}). İptal ettiyseniz ödemeyi pasife alabilirsiniz.`,
      }
    }
    return {
      badge: 'Bitiş Tarihi Geçti',
      message: `Belirlediğiniz bitiş tarihi ${pastDays} gün önceydi (${formattedDate}). Aboneliği iptal ettiyseniz pasife alabilirsiniz.`,
    }
  }

  if (kind === 'payment_overdue') {
    return {
      badge: 'Vadesi Geçti',
      message: `Ödeme tarihi (${formattedDate}) geçti. Ödemenizi kontrol edebilirsiniz.`,
    }
  }

  if (kind === 'payment_due') {
    const remaining = diffIsoDays(todayIso, dueDate)
    if (remaining === 0) {
      return {
        badge: 'Bugün',
        message: `Ödemeniz bugün (${formattedDate}).`,
      }
    }
    if (remaining === 1) {
      return {
        badge: 'Yarın',
        message: `Ödemeniz yarın (${formattedDate}).`,
      }
    }
    if (remaining >= 2) {
      return {
        badge: 'Yaklaşan Ödeme',
        message: `Ödemenize ${remaining} gün kaldı (${formattedDate}).`,
      }
    }
    return {
      badge: 'Ödeme Hatırlatması',
      message: `Ödeme tarihi: ${formattedDate}.`,
    }
  }

  return {
    badge: 'Yaklaşan Ödeme',
    message: `Yaklaşan ödeme tarihi: ${formattedDate}.`,
  }
}
