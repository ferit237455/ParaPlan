
export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[]

export type Database = {

  "graphql_public": {
          Tables: {
            [_ in never]: never
          }
          Views: {
            [_ in never]: never
          }
          Functions: {
            "graphql":
{ Args: { "extensions"?: Json,"operationName"?: string,"query"?: string,"variables"?: Json }; Returns: Json
                           }
          }
          Enums: {
            [_ in never]: never
          }
          CompositeTypes: {
            [_ in never]: never
          }
        },"public": {
          Tables: {
            "household_join_codes": {
                  Row: {
                    "code": string,"created_at": string,"created_by": string | null,"deactivated_at": string | null,"id": string,"is_active": boolean,"workspace_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "code": string,"created_at"?: string,"created_by"?: string | null,"deactivated_at"?: string | null,"id"?: string,"is_active"?: boolean,"workspace_id": string
                  }
                  Update: {
                    "code"?: string,"created_at"?: string,"created_by"?: string | null,"deactivated_at"?: string | null,"id"?: string,"is_active"?: boolean,"workspace_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "household_join_codes_created_by_fkey"
      columns: ["created_by"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "household_join_codes_workspace_id_fkey"
      columns: ["workspace_id"]
isOneToOne: false
      referencedRelation: "workspaces"
      referencedColumns: ["id"]
    }
                  ]
                },"join_code_attempts": {
                  Row: {
                    "attempted_at": string,"id": number,"success": boolean,"user_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "attempted_at"?: string,"id"?: never,"success": boolean,"user_id": string
                  }
                  Update: {
                    "attempted_at"?: string,"id"?: never,"success"?: boolean,"user_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "join_code_attempts_user_id_fkey"
      columns: ["user_id"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    }
                  ]
                },"notifications": {
                  Row: {
                    "created_at": string,"due_date": string,"id": string,"kind": string,"payment_id": string,"read_at": string | null,"user_id": string,"workspace_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"due_date": string,"id"?: string,"kind": string,"payment_id": string,"read_at"?: string | null,"user_id": string,"workspace_id": string
                  }
                  Update: {
                    "created_at"?: string,"due_date"?: string,"id"?: string,"kind"?: string,"payment_id"?: string,"read_at"?: string | null,"user_id"?: string,"workspace_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "notifications_payment_id_fkey"
      columns: ["payment_id"]
isOneToOne: false
      referencedRelation: "recurring_payments"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "notifications_user_id_fkey"
      columns: ["user_id"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "notifications_workspace_id_fkey"
      columns: ["workspace_id"]
isOneToOne: false
      referencedRelation: "workspaces"
      referencedColumns: ["id"]
    }
                  ]
                },"payment_history": {
                  Row: {
                    "amount": number,"due_date": string,"id": string,"payment_id": string,"recorded_at": string,"recorded_by": string | null,"status": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount": number,"due_date": string,"id"?: string,"payment_id": string,"recorded_at"?: string,"recorded_by"?: string | null,"status": string
                  }
                  Update: {
                    "amount"?: number,"due_date"?: string,"id"?: string,"payment_id"?: string,"recorded_at"?: string,"recorded_by"?: string | null,"status"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "payment_history_payment_id_fkey"
      columns: ["payment_id"]
isOneToOne: false
      referencedRelation: "recurring_payments"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "payment_history_recorded_by_fkey"
      columns: ["recorded_by"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    }
                  ]
                },"profiles": {
                  Row: {
                    "avatar_url": string | null,"created_at": string,"full_name": string | null,"id": string,"updated_at": string
                  }
                  ComputedFields: never
                  Insert: {
                    "avatar_url"?: string | null,"created_at"?: string,"full_name"?: string | null,"id": string,"updated_at"?: string
                  }
                  Update: {
                    "avatar_url"?: string | null,"created_at"?: string,"full_name"?: string | null,"id"?: string,"updated_at"?: string
                  }
                  Relationships: [

                  ]
                },"recurring_payments": {
                  Row: {
                    "amount": number,"assigned_to": string | null,"category": string,"created_at": string,"created_by": string | null,"end_date": string | null,"frequency": string,"id": string,"is_active": boolean,"name": string,"next_due_date": string,"notes": string | null,"reminder_days": number,"start_date": string,"updated_at": string,"workspace_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "amount": number,"assigned_to"?: string | null,"category": string,"created_at"?: string,"created_by"?: string | null,"end_date"?: string | null,"frequency": string,"id"?: string,"is_active"?: boolean,"name": string,"next_due_date": string,"notes"?: string | null,"reminder_days"?: number,"start_date"?: string,"updated_at"?: string,"workspace_id": string
                  }
                  Update: {
                    "amount"?: number,"assigned_to"?: string | null,"category"?: string,"created_at"?: string,"created_by"?: string | null,"end_date"?: string | null,"frequency"?: string,"id"?: string,"is_active"?: boolean,"name"?: string,"next_due_date"?: string,"notes"?: string | null,"reminder_days"?: number,"start_date"?: string,"updated_at"?: string,"workspace_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "recurring_payments_created_by_fkey"
      columns: ["created_by"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "recurring_payments_workspace_id_fkey"
      columns: ["workspace_id"]
isOneToOne: false
      referencedRelation: "workspaces"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "rp_assigned_member_fk"
      columns: ["workspace_id","assigned_to"]
isOneToOne: false
      referencedRelation: "workspace_members"
      referencedColumns: ["workspace_id","user_id"]
    }
                  ]
                },"workspace_members": {
                  Row: {
                    "joined_at": string,"role": string,"user_id": string,"workspace_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "joined_at"?: string,"role"?: string,"user_id": string,"workspace_id": string
                  }
                  Update: {
                    "joined_at"?: string,"role"?: string,"user_id"?: string,"workspace_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "workspace_members_user_id_fkey"
      columns: ["user_id"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "workspace_members_workspace_id_fkey"
      columns: ["workspace_id"]
isOneToOne: false
      referencedRelation: "workspaces"
      referencedColumns: ["id"]
    }
                  ]
                },"workspaces": {
                  Row: {
                    "created_at": string,"id": string,"name": string,"owner_id": string,"type": string
                  }
                  ComputedFields: never
                  Insert: {
                    "created_at"?: string,"id"?: string,"name": string,"owner_id": string,"type": string
                  }
                  Update: {
                    "created_at"?: string,"id"?: string,"name"?: string,"owner_id"?: string,"type"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "workspaces_owner_id_fkey"
      columns: ["owner_id"]
isOneToOne: false
      referencedRelation: "profiles"
      referencedColumns: ["id"]
    }
                  ]
                }
          }
          Views: {
            [_ in never]: never
          }
          Functions: {
            "close_household":
{ Args: { "p_workspace_id": string }; Returns: undefined
                           },
"create_household":
{ Args: { "p_name": string }; Returns: Json
                           },
"disable_join_code":
{ Args: { "p_workspace_id": string }; Returns: undefined
                           },
"get_household_detail":
{ Args: { "p_workspace_id": string }; Returns: Json
                           },
"get_join_code":
{ Args: { "p_workspace_id": string }; Returns: string
                           },
"get_my_households":
{ Args: Record<PropertyKey, never>; Returns: {
              "active_payment_count": number,"created_at": string,"id": string,"member_count": number,"monthly_total": string,"my_role": string,"name": string,"owner_id": string
            }[]
                           },
"get_workspace_dashboard":
{ Args: { "p_workspace_id": string }; Returns: Json
                           },
"get_workspace_payments":
{ Args: { "p_workspace_id": string }; Returns: {
              "amount": string,"assigned_to": string,"category": string,"created_at": string,"created_by": string,"effective_next_due_date": string,"end_date": string,"frequency": string,"id": string,"is_active": boolean,"monthly_equivalent": string,"name": string,"next_due_date": string,"notes": string,"start_date": string,"updated_at": string,"workspace_id": string
            }[]
                           },
"join_household_by_code":
{ Args: { "p_code": string }; Returns: Json
                           },
"leave_household":
{ Args: { "p_workspace_id": string }; Returns: undefined
                           },
"mark_all_notifications_read":
{ Args: Record<PropertyKey, never>; Returns: number
                           },
"mark_notification_read":
{ Args: { "p_notification_id": string }; Returns: undefined
                           },
"regenerate_join_code":
{ Args: { "p_workspace_id": string }; Returns: string
                           },
"remove_member":
{ Args: { "p_target_user_id": string,"p_workspace_id": string }; Returns: undefined
                           },
"set_member_role":
{ Args: { "p_role": string,"p_target_user_id": string,"p_workspace_id": string }; Returns: undefined
                           },
"sync_my_notifications":
{ Args: Record<PropertyKey, never>; Returns: number
                           },
"transfer_ownership":
{ Args: { "p_new_owner_id": string,"p_workspace_id": string }; Returns: undefined
                           }
          }
          Enums: {
            [_ in never]: never
          }
          CompositeTypes: {
            [_ in never]: never
          }
        }
}

type DatabaseWithoutInternals = Omit<Database, '__InternalSupabase'>

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
  ? (DefaultSchema["Tables"] & DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
      Row: infer R
    }
    ? R
    : never
  : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Insert: infer I
    }
    ? I
    : never
  : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Update: infer U
    }
    ? U
    : never
  : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never
> = DefaultSchemaEnumNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
  ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
  : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never
> = PublicCompositeTypeNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
  ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
  : never

export const Constants = {
  "graphql_public": {
          Enums: {

          }
        },"public": {
          Enums: {

          }
        }
} as const
