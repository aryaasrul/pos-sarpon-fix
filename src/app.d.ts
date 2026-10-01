import type { SupabaseClient, User } from '@supabase/supabase-js';

declare global {
  namespace App {
    interface Locals {
      supabase: SupabaseClient;
      sesiAman: () => Promise<{ user: User | null; peran: 'owner' | 'kasir' | null }>;
    }
    interface PageData {
      user: { id: string; email: string | null } | null;
      peran: 'owner' | 'kasir' | null;
    }
  }
}

export {};
