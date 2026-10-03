import type { Db } from '$lib/server/supabase';

export type LabaRugi = {
  pendapatan: number; hpp_terjual: number; laba_kotor: number;
  beban: number; susut: number; laba_bersih: number;
};

export type BarisArusKas = {
  kode: string; nama: string;
  tipe_akun: 'pendapatan' | 'persediaan' | 'beban' | 'ekuitas' | 'transfer';
  total: number;
};

export type BarisLot = {
  lot_id: number; nama: string; kelompok: string | null;
  pendapatan: number; hpp: number; laba: number;
  gelas: number; susut_gram: number;
};

export async function labaRugi(db: Db, dari: string, sampai: string): Promise<LabaRugi> {
  const { data, error } = await db.rpc('laporan_laba_rugi', {
    p_dari: dari, p_sampai: sampai
  });
  if (error) throw new Error(`Gagal memuat laba rugi: ${error.message}`);

  const b = (data as LabaRugi[])[0];
  return {
    pendapatan: Number(b?.pendapatan ?? 0),
    hpp_terjual: Number(b?.hpp_terjual ?? 0),
    laba_kotor: Number(b?.laba_kotor ?? 0),
    beban: Number(b?.beban ?? 0),
    susut: Number(b?.susut ?? 0),
    laba_bersih: Number(b?.laba_bersih ?? 0)
  };
}

export async function arusKas(
  db: Db, dari: string, sampai: string
): Promise<BarisArusKas[]> {
  const { data, error } = await db.rpc('laporan_arus_kas', {
    p_dari: dari, p_sampai: sampai
  });
  if (error) throw new Error(`Gagal memuat arus kas: ${error.message}`);
  return (data as BarisArusKas[]).map((r) => ({ ...r, total: Number(r.total) }));
}

/** Lewat RPC owner-only (bukan view — view bocor ke kasir). */
export async function untungPerLot(db: Db): Promise<BarisLot[]> {
  const { data, error } = await db.rpc('untung_per_lot');
  if (error) throw new Error(`Gagal memuat untung per lot: ${error.message}`);
  return (data as BarisLot[]).map((r) => ({
    ...r,
    pendapatan: Number(r.pendapatan), hpp: Number(r.hpp), laba: Number(r.laba),
    gelas: Number(r.gelas), susut_gram: Number(r.susut_gram)
  }));
}
