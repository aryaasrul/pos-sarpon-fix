import type { SupabaseClient } from '@supabase/supabase-js';

/** Semua service menerima client dari locals, tidak membuat sendiri,
 *  supaya sesi user selalu ikut dan RLS tetap berlaku. */
export type Db = SupabaseClient;
