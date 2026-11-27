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
        badge: 'Bitiş Yaklaşıyor',
        message: `Aboneliğiniz yarın (${formattedDate}) sona eriyor. Yenilenmeden önce kontrol etmeyi unutmayın.`,
      }
    }
    if (remaining > 1) {
      return {
        badge: 'Bitiş Yaklaşıyor',
        message: `Aboneliğinizin bitiş tarihine ${remaining} gün kaldı (${formattedDate}). Yenilenmeden önce kontrol etmeyi unutmayın.`,
      }
    }
    if (remaining === 0) {
      return {
        badge: 'Bitiş Yaklaşıyor',
        message: `Aboneliğiniz bugün (${formattedDate}) sona eriyor. Aboneliğinizi kontrol etmeyi unutmayın.`,
      }
    }
    const pastDays = Math.abs(remaining)
    return {
      badge: 'Süre Doldu',
      message: `Aboneliğinizin bitiş tarihi ${pastDays} gün önceydi (${formattedDate}). Aboneliğinizi kontrol etmeyi unutmayın.`,
    }
  }

  if (kind === 'ending_today') {
    const pastDays = diffIsoDays(dueDate, todayIso)
    if (pastDays <= 0) {
      return {
        badge: 'Bugün Sona Eriyor',
        message: `Aboneliğiniz bugün sona eriyor (${formattedDate}). Aboneliğinizi kontrol etmeyi unutmayın.`,
      }
    }
    return {
      badge: 'Bitiş Tarihi Geçti',
      message: `Aboneliğinizin bitiş tarihi ${pastDays} gün önceydi (${formattedDate}). Aboneliğinizi kontrol etmeyi unutmayın.`,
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
