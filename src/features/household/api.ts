import { supabase } from '@/lib/supabase'
import type { HouseholdRole } from './schemas'

export interface HouseholdListItem {
  id: string
  name: string
  owner_id: string
  my_role: HouseholdRole
  member_count: number
  active_payment_count: number
  monthly_total: string
  created_at: string
}

export interface HouseholdCategorySlice {
  category: string
  monthly_total: string
  item_count: number
}

export interface HouseholdAssigneeSlice {
  user_id: string | null
  full_name: string
  is_unassigned: boolean
  monthly_total: string
  item_count: number
}

export interface HouseholdMemberItem {
  user_id: string
  full_name: string
  role: HouseholdRole
  joined_at: string
}

export interface HouseholdDetail {
  id: string
  name: string
  owner_id: string
  my_role: HouseholdRole
  created_at: string
  member_count: number
  active_payment_count: number
  monthly_total: string
  yearly_total: string
  category_breakdown: HouseholdCategorySlice[]
  assignee_breakdown: HouseholdAssigneeSlice[]
  members: HouseholdMemberItem[]
}

export interface CreateHouseholdResult {
  workspace_id: string
  name: string
  code: string
}

export type JoinHouseholdStatus =
  | 'joined'
  | 'already_member'
  | 'invalid_code'
  | 'rate_limited'
  | 'household_full'

export interface JoinHouseholdResult {
  status: JoinHouseholdStatus
  workspace_id?: string
  workspace_name?: string
}

function getClient() {
  if (!supabase) {
    throw new Error('Supabase bağlantısı yapılandırılmamış.')
  }
  return supabase
}

export async function fetchMyHouseholds(): Promise<HouseholdListItem[]> {
  const client = getClient()
  const { data, error } = await client.rpc('get_my_households')
  if (error) throw error
  return (data ?? []).map((row) => ({
    ...row,
    my_role: row.my_role as HouseholdRole,
  }))
}

export async function fetchHouseholdDetail(
  workspaceId: string,
): Promise<HouseholdDetail> {
  const client = getClient()
  const { data, error } = await client.rpc('get_household_detail', {
    p_workspace_id: workspaceId,
  })
  if (error) throw error
  return data as unknown as HouseholdDetail
}

export async function createHousehold(
  name: string,
): Promise<CreateHouseholdResult> {
  const client = getClient()
  const { data, error } = await client.rpc('create_household', {
    p_name: name.trim(),
  })
  if (error) throw error
  return data as unknown as CreateHouseholdResult
}

export async function joinHouseholdByCode(
  code: string,
): Promise<JoinHouseholdResult> {
  const client = getClient()
  const { data, error } = await client.rpc('join_household_by_code', {
    p_code: code,
  })
  if (error) throw error
  return data as unknown as JoinHouseholdResult
}

export async function fetchJoinCode(
  workspaceId: string,
): Promise<string | null> {
  const client = getClient()
  const { data, error } = await client.rpc('get_join_code', {
    p_workspace_id: workspaceId,
  })
  if (error) throw error
  return data ?? null
}

export async function regenerateJoinCode(workspaceId: string): Promise<string> {
  const client = getClient()
  const { data, error } = await client.rpc('regenerate_join_code', {
    p_workspace_id: workspaceId,
  })
  if (error) throw error
  return data
}

export async function disableJoinCode(workspaceId: string): Promise<void> {
  const client = getClient()
  const { error } = await client.rpc('disable_join_code', {
    p_workspace_id: workspaceId,
  })
  if (error) throw error
}

export async function renameHousehold(
  workspaceId: string,
  name: string,
): Promise<void> {
  const client = getClient()
  const { error } = await client
    .from('workspaces')
    .update({ name: name.trim() })
    .eq('id', workspaceId)
  if (error) throw error
}

export async function leaveHousehold(workspaceId: string): Promise<void> {
  const client = getClient()
  const { error } = await client.rpc('leave_household', {
    p_workspace_id: workspaceId,
  })
  if (error) throw error
}

export async function removeMember(
  workspaceId: string,
  targetUserId: string,
): Promise<void> {
  const client = getClient()
  const { error } = await client.rpc('remove_member', {
    p_workspace_id: workspaceId,
    p_target_user_id: targetUserId,
  })
  if (error) throw error
}

export async function setMemberRole(
  workspaceId: string,
  targetUserId: string,
  role: 'admin' | 'member',
): Promise<void> {
  const client = getClient()
  const { error } = await client.rpc('set_member_role', {
    p_workspace_id: workspaceId,
    p_target_user_id: targetUserId,
    p_role: role,
  })
  if (error) throw error
}

export async function transferOwnership(
  workspaceId: string,
  newOwnerId: string,
): Promise<void> {
  const client = getClient()
  const { error } = await client.rpc('transfer_ownership', {
    p_workspace_id: workspaceId,
    p_new_owner_id: newOwnerId,
  })
  if (error) throw error
}

export async function closeHousehold(workspaceId: string): Promise<void> {
  const client = getClient()
  const { error } = await client.rpc('close_household', {
    p_workspace_id: workspaceId,
  })
  if (error) throw error
}
