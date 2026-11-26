/**
 * Veritabanı tipleri Faz 1 migration'ları uygulandıktan sonra
 * `supabase gen types typescript --local` ile otomatik üretilecektir.
 */
export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export interface Database {
  public: {
    Tables: Record<string, never>
    Views: Record<string, never>
    Functions: Record<string, never>
    Enums: Record<string, never>
  }
}
