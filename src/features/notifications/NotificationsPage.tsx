import { useMemo, useState } from 'react'
import { useNavigate } from 'react-router'
import { Bell, Check, CheckCheck } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { Card, CardContent } from '@/components/ui/card'
import { useAuth } from '@/features/auth/authContext'
import { useWorkspaceStore } from '@/stores/workspaceStore'
import { cn } from '@/lib/utils'
import type { NotificationItem } from './api'
import { getNotificationCopy } from './messages'
import {
  useMarkAllNotificationsRead,
  useMarkNotificationRead,
  useNotificationsList,
} from './useNotifications'

type NotificationFilter = 'unread' | 'all'

export function NotificationsPage() {
  const { user } = useAuth()
  const navigate = useNavigate()
  const setActiveWorkspace = useWorkspaceStore((s) => s.setActiveWorkspace)

  const {
    data: notifications = [],
    isLoading,
    error,
  } = useNotificationsList(Boolean(user))
  const markRead = useMarkNotificationRead()
  const markAllRead = useMarkAllNotificationsRead()
  const [filter, setFilter] = useState<NotificationFilter>('unread')
  const [bulkStatus, setBulkStatus] = useState<{
    type: 'success' | 'error'
    message: string
  } | null>(null)

  const unreadCount = useMemo(
    () => notifications.filter((item) => item.read_at === null).length,
    [notifications],
  )

  const filtered = useMemo(() => {
    if (filter === 'unread') {
      return notifications.filter((item) => item.read_at === null)
    }
    return notifications
  }, [notifications, filter])

  const handleOpenNotification = (item: NotificationItem) => {
    if (item.read_at === null) {
      markRead.mutate(item.id)
    }
    setActiveWorkspace(item.workspace_id)
    navigate(`/payments/${item.payment_id}/edit`)
  }

  const handleMarkAllRead = () => {
    if (markAllRead.isPending || unreadCount === 0) return
    setBulkStatus(null)
    markAllRead.mutate(undefined, {
      onSuccess: (updatedCount) => {
        setBulkStatus({
          type: 'success',
          message:
            updatedCount > 0
              ? `${updatedCount} bildirim okundu olarak işaretlendi.`
              : 'Okunmamış bildirim bulunamadı.',
        })
      },
      onError: () => {
        setBulkStatus({
          type: 'error',
          message:
            'Bildirimler okundu olarak işaretlenemedi. Lütfen tekrar deneyin.',
        })
      },
    })
  }

  return (
    <section className="space-y-6">
      <div className="space-y-1">
        <h1 className="text-2xl font-semibold tracking-tight text-foreground">
          Bildirimler
        </h1>
        <p className="text-sm text-muted-foreground">
          Yaklaşan abonelik bitiş tarihleri ve uygulama içi hatırlatmalar.
        </p>
      </div>

      {/* Okunmamış / Tümü sekmeleri ve toplu okundu aksiyonu */}
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div
          role="tablist"
          aria-label="Bildirim filtresi"
          className="flex flex-wrap gap-2"
        >
          {(
            [
              { value: 'unread', label: 'Okunmamış', count: unreadCount },
              { value: 'all', label: 'Tümü', count: notifications.length },
            ] as const
          ).map((tab) => {
            const isSelected = filter === tab.value
            return (
              <button
                key={tab.value}
                type="button"
                role="tab"
                aria-selected={isSelected}
                onClick={() => setFilter(tab.value)}
                className={cn(
                  'inline-flex h-10 items-center gap-1.5 rounded-xl px-3.5 text-sm font-medium transition-colors cursor-pointer',
                  isSelected
                    ? 'bg-primary text-primary-foreground'
                    : 'border border-border bg-card text-muted-foreground hover:bg-secondary hover:text-foreground',
                )}
              >
                <span>{tab.label}</span>
                <span
                  className={cn(
                    'rounded-full px-1.5 py-0.5 text-xs',
                    isSelected
                      ? 'bg-primary-foreground/20 text-primary-foreground'
                      : 'bg-secondary text-secondary-foreground',
                  )}
                >
                  {tab.count}
                </span>
              </button>
            )
          })}
        </div>

        {!isLoading && !error && unreadCount > 0 && (
          <Button
            type="button"
            variant="outline"
            size="sm"
            disabled={markAllRead.isPending}
            onClick={handleMarkAllRead}
            className="h-10 w-full sm:w-auto"
          >
            <CheckCheck className="size-4" />
            {markAllRead.isPending
              ? 'İşaretleniyor…'
              : 'Tümünü okundu işaretle'}
          </Button>
        )}
      </div>

      {bulkStatus && (
        <div
          role={bulkStatus.type === 'error' ? 'alert' : 'status'}
          className={cn(
            'rounded-xl border px-4 py-3 text-sm',
            bulkStatus.type === 'error'
              ? 'border-destructive/25 bg-destructive/8 text-destructive'
              : 'border-primary/25 bg-accent/40 text-foreground',
          )}
        >
          {bulkStatus.message}
        </div>
      )}

      {isLoading && (
        <Card>
          <CardContent className="py-10 text-center text-sm text-muted-foreground">
            Bildirimler yükleniyor…
          </CardContent>
        </Card>
      )}

      {error && (
        <div
          role="alert"
          className="rounded-xl border border-destructive/25 bg-destructive/8 p-4 text-sm text-destructive"
        >
          Bildirimler yüklenirken bir hata oluştu. Lütfen sayfayı yenileyin.
        </div>
      )}

      {!isLoading && !error && filtered.length === 0 && (
        <Card>
          <CardContent className="flex flex-col items-center gap-2 py-12 text-center">
            <div className="flex size-11 items-center justify-center rounded-2xl bg-secondary text-muted-foreground">
              <Bell className="size-5" />
            </div>
            <p className="text-base font-medium text-foreground">
              {filter === 'unread'
                ? 'Okunmamış bildiriminiz yok'
                : 'Henüz bildiriminiz bulunmuyor'}
            </p>
            <p className="max-w-md text-sm text-muted-foreground">
              Yaklaşan ödemeleriniz ve bitiş tarihi olan abonelikleriniz için
              burada hatırlatma görürsünüz.
            </p>
          </CardContent>
        </Card>
      )}

      {!isLoading && !error && filtered.length > 0 && (
        <div className="space-y-3">
          {filtered.map((item) => {
            const isUnread = item.read_at === null
            const copy = getNotificationCopy(item.kind, item.due_date)
            const paymentName = item.payment?.name ?? 'Ödeme kaydı'
            const workspaceLabel =
              item.workspace?.type === 'personal'
                ? 'Kişisel'
                : (item.workspace?.name ?? 'Çalışma Alanı')

            return (
              <Card
                key={item.id}
                className={cn(
                  'transition-colors',
                  isUnread
                    ? 'border-primary/30 bg-accent/25'
                    : 'bg-card opacity-85',
                )}
              >
                <CardContent className="p-4 sm:p-5">
                  <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                    <button
                      type="button"
                      onClick={() => handleOpenNotification(item)}
                      className="min-w-0 flex-1 space-y-1.5 text-left cursor-pointer"
                    >
                      <div className="flex flex-wrap items-center gap-2">
                        {isUnread && (
                          <span
                            aria-label="Okunmamış"
                            className="size-2 shrink-0 rounded-full bg-primary"
                          />
                        )}
                        <span className="truncate text-base font-semibold text-foreground">
                          {paymentName}
                        </span>
                        <span className="rounded-full bg-secondary px-2.5 py-0.5 text-xs font-medium text-secondary-foreground">
                          {workspaceLabel}
                        </span>
                        <span
                          className={cn(
                            'rounded-full px-2.5 py-0.5 text-xs font-medium',
                            item.kind === 'ending_today'
                              ? 'bg-destructive/10 text-destructive'
                              : 'bg-accent text-accent-foreground',
                          )}
                        >
                          {copy.badge}
                        </span>
                      </div>

                      <p className="text-sm leading-relaxed text-muted-foreground">
                        {copy.message}
                      </p>
                    </button>

                    {isUnread && (
                      <div className="flex shrink-0 sm:pl-3">
                        <Button
                          type="button"
                          variant="outline"
                          size="sm"
                          disabled={markRead.isPending || markAllRead.isPending}
                          onClick={(e) => {
                            e.stopPropagation()
                            markRead.mutate(item.id)
                          }}
                          className="h-11 w-full sm:h-9 sm:w-auto"
                        >
                          <Check className="size-4" />
                          Okundu
                        </Button>
                      </div>
                    )}
                  </div>
                </CardContent>
              </Card>
            )
          })}
        </div>
      )}
    </section>
  )
}
