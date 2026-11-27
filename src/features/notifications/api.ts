import { supabase } from '@/lib/supabase'

export type NotificationKind =
  | 'payment_due'
  | 'payment_overdue'
  | 'ending_soon'
  | 'ending_today'

export interface NotificationItem {
  id: string
  user_id: string
  workspace_id: string
  payment_id: string
  kind: NotificationKind
  due_date: string
  read_at: string | null
  created_at: string
  payment: {
    id: string
    name: string
    amount: string
    category: string
  } | null
  workspace: {
    id: string
    name: string
    type: string
  } | null
}

function getClient() {
  if (!supabase) {
    throw new Error('Supabase bağlantısı yapılandırılmamış.')
  }
  return supabase
}

export async function syncMyNotifications(): Promise<number> {
  const client = getClient()
  const { data, error } = await client.rpc('sync_my_notifications')
  if (error) throw error
  return typeof data === 'number' ? data : 0
}

export async function fetchNotifications(): Promise<NotificationItem[]> {
  const client = getClient()
  const { data, error } = await client
    .from('notifications')
    .select(
      `
        id,
        user_id,
        workspace_id,
        payment_id,
        kind,
        due_date,
        read_at,
        created_at,
        recurring_payments (
          id,
          name,
          amount,
          category
        ),
        workspaces (
          id,
          name,
          type
        )
      `,
    )
    .order('created_at', { ascending: false })

  if (error) throw error

  return (data ?? []).map((row) => {
    const rawPayment = Array.isArray(row.recurring_payments)
      ? row.recurring_payments[0]
      : row.recurring_payments
    const rawWorkspace = Array.isArray(row.workspaces)
      ? row.workspaces[0]
      : row.workspaces

    return {
      id: row.id,
      user_id: row.user_id,
      workspace_id: row.workspace_id,
      payment_id: row.payment_id,
      kind: row.kind as NotificationKind,
      due_date: row.due_date,
      read_at: row.read_at,
      created_at: row.created_at,
      payment: rawPayment
        ? {
            id: rawPayment.id,
            name: rawPayment.name,
            amount: String(rawPayment.amount),
            category: rawPayment.category,
          }
        : null,
      workspace: rawWorkspace
        ? {
            id: rawWorkspace.id,
            name: rawWorkspace.name,
            type: rawWorkspace.type,
          }
        : null,
    }
  })
}

export async function markNotificationRead(
  notificationId: string,
): Promise<void> {
  const client = getClient()
  const { error } = await client.rpc('mark_notification_read', {
    p_notification_id: notificationId,
  })
  if (error) throw error
}

export async function markAllNotificationsRead(): Promise<number> {
  const client = getClient()
  const { data, error } = await client.rpc('mark_all_notifications_read')
  if (error) throw error
  return typeof data === 'number' ? data : 0
}
