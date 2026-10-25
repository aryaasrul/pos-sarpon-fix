import type { User } from '@supabase/supabase-js';
import type { Db } from '$lib/server/supabase';

declare global {
  namespace App {
    interface Locals {
      supabase: Db;
      sesiAman: () => Promise<{ user: User | null; peran: 'owner' | 'kasir' | null }>;
    }
    interface PageData {
      user: { id: string; email: string | null } | null;
      peran: 'owner' | 'kasir' | null;
    }
  }
}

export {};
