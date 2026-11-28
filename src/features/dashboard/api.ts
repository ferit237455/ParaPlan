import { supabase } from '@/lib/supabase'

export interface DashboardCategorySlice {
  category: string
  monthly_total: string
  count: number
}

export interface DashboardPaymentSlice {
  id: string | null
  name: string
  category: string | null
  monthly_total: string
  is_other: boolean
}

export interface DashboardUpcomingPayment {
  id: string
  name: string
  category: string
  amount: string
  frequency: string
  effective_next_due_date: string
  days_until: number
  end_date: string | null
}

export interface WorkspaceDashboardData {
  today: string
  active_count: number
  monthly_total: string
  yearly_total: string
  current_month_planned_total: string
  current_month_planned_count: number
  by_category: DashboardCategorySlice[]
  by_payment: DashboardPaymentSlice[]
  upcoming_payments: DashboardUpcomingPayment[]
}

export async function fetchWorkspaceDashboard(
  workspaceId: string,
): Promise<WorkspaceDashboardData> {
  if (!supabase) {
    throw new Error('Supabase bağlantısı yapılandırılmamış.')
  }

  const { data, error } = await supabase.rpc('get_workspace_dashboard', {
    p_workspace_id: workspaceId,
  })

  if (error) throw error

  return data as unknown as WorkspaceDashboardData
}
