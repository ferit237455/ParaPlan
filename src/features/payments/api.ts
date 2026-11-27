import { supabase } from '@/lib/supabase'
import { normalizeAmountForDb } from '@/lib/money'
import type { Database } from '@/types/database.types'
import type { PaymentCategory, PaymentFrequency } from './constants'

export type WorkspacePaymentRow =
  Database['public']['Functions']['get_workspace_payments']['Returns'][number]

export type RecurringPaymentRecord =
  Database['public']['Tables']['recurring_payments']['Row']

export interface CreatePaymentInput {
  workspace_id: string
  assigned_to?: string | null
  name: string
  amount: string
  category: PaymentCategory
  frequency: PaymentFrequency
  next_due_date: string
  end_date: string | null
  notes: string | null
}

export interface UpdatePaymentInput {
  id: string
  assigned_to?: string | null
  name: string
  amount: string
  category: PaymentCategory
  frequency: PaymentFrequency
  next_due_date: string
  end_date: string | null
  notes: string | null
  is_active: boolean
}

function getClient() {
  if (!supabase) {
    throw new Error('Supabase bağlantısı yapılandırılmamış.')
  }
  return supabase
}

export async function fetchWorkspacePayments(
  workspaceId: string,
): Promise<WorkspacePaymentRow[]> {
  const client = getClient()
  const { data, error } = await client.rpc('get_workspace_payments', {
    p_workspace_id: workspaceId,
  })
  if (error) throw error
  return data ?? []
}

export async function fetchPaymentById(
  paymentId: string,
): Promise<RecurringPaymentRecord | null> {
  const client = getClient()
  const { data, error } = await client
    .from('recurring_payments')
    .select('*')
    .eq('id', paymentId)
    .maybeSingle()
  if (error) throw error
  return data
}

/**
 * Yeni kayıtta start_date = next_due_date olarak kaydedilir.
 * created_by veritabanı DEFAULT + trigger ile otomatik atanır (gönderilmez).
 */
export async function createPayment(
  input: CreatePaymentInput,
): Promise<RecurringPaymentRecord> {
  const client = getClient()
  const normalizedAmount = normalizeAmountForDb(input.amount)
  const { data, error } = await client
    .from('recurring_payments')
    .insert({
      workspace_id: input.workspace_id,
      assigned_to: input.assigned_to || null,
      name: input.name.trim(),
      amount: normalizedAmount as unknown as number,
      category: input.category,
      frequency: input.frequency,
      start_date: input.next_due_date,
      next_due_date: input.next_due_date,
      end_date: input.end_date || null,
      notes: input.notes?.trim() ? input.notes.trim() : null,
      is_active: true,
    })
    .select()
    .single()
  if (error) throw error
  return data
}

/**
 * Düzenleme sırasında start_date, workspace_id ve created_by kesinlikle gönderilmez.
 */
export async function updatePayment(
  input: UpdatePaymentInput,
): Promise<RecurringPaymentRecord> {
  const client = getClient()
  const normalizedAmount = normalizeAmountForDb(input.amount)
  const { data, error } = await client
    .from('recurring_payments')
    .update({
      assigned_to: input.assigned_to || null,
      name: input.name.trim(),
      amount: normalizedAmount as unknown as number,
      category: input.category,
      frequency: input.frequency,
      next_due_date: input.next_due_date,
      end_date: input.end_date || null,
      notes: input.notes?.trim() ? input.notes.trim() : null,
      is_active: input.is_active,
    })
    .eq('id', input.id)
    .select()
    .single()
  if (error) throw error
  return data
}

export async function togglePaymentActive(
  paymentId: string,
  nextActive: boolean,
): Promise<RecurringPaymentRecord> {
  const client = getClient()
  const { data, error } = await client
    .from('recurring_payments')
    .update({ is_active: nextActive })
    .eq('id', paymentId)
    .select()
    .single()
  if (error) throw error
  return data
}

export async function deletePayment(paymentId: string): Promise<void> {
  const client = getClient()
  const { error } = await client
    .from('recurring_payments')
    .delete()
    .eq('id', paymentId)
  if (error) throw error
}
