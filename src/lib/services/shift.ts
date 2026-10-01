import type { Db } from '$lib/server/supabase';

export type Shift = {
  id: number; dibuka_oleh: string; dibuka_pada: string;
  kas_awal: number; ditutup_pada: string | null;
};

export async function shiftTerbuka(db: Db): Promise<Shift | null> {
  const { data, error } = await db.from('shift')
    .select('id, dibuka_oleh, dibuka_pada, kas_awal, ditutup_pada')
    .is('ditutup_pada', null).maybeSingle();
  if (error) throw new Error(`Gagal memuat shift: ${error.message}`);
  return data as Shift | null;
}

export async function bukaShift(db: Db, userId: string, kasAwal: number): Promise<void> {
  const { error } = await db.from('shift')
    .insert({ dibuka_oleh: userId, kas_awal: kasAwal });
  if (error) throw new Error(`Gagal membuka shift: ${error.message}`);
}

export async function tutupShift(db: Db, id: number, userId: string): Promise<void> {
  const { error } = await db.from('shift')
    .update({ ditutup_pada: new Date().toISOString(), ditutup_oleh: userId })
    .eq('id', id);
  if (error) throw new Error(`Gagal menutup shift: ${error.message}`);
}
