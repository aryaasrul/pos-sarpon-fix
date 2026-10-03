import type { Db } from '$lib/server/supabase';
import { tanggalJakarta } from './bahan';

export type BarisResep = {
  peran: 'bean' | 'tetap';
  bahan_id: number | null;
  bahan_nama?: string;
  jumlah: number;
};

export async function resepAktif(
  db: Db, produkId: number
): Promise<{ id: number; versi: number; baris: BarisResep[] } | null> {
  const { data: versi, error: e1 } = await db.from('resep_versi')
    .select('id, versi, berlaku_dari')
    .eq('produk_id', produkId)
    .lte('berlaku_dari', tanggalJakarta())
    .order('berlaku_dari', { ascending: false })
    .order('versi', { ascending: false })
    .limit(1).maybeSingle();
  if (e1) throw new Error(`Gagal memuat resep: ${e1.message}`);
  if (!versi) return null;

  const { data: baris, error: e2 } = await db.from('resep_baris')
    .select('peran, bahan_id, jumlah, bahan(nama)')
    .eq('resep_versi_id', versi.id);
  if (e2) throw new Error(`Gagal memuat baris resep: ${e2.message}`);

  return {
    id: versi.id,
    versi: versi.versi,
    baris: (baris as unknown as Array<BarisResep & { bahan: { nama: string } | null }>)
      .map((b) => ({
        peran: b.peran, bahan_id: b.bahan_id,
        bahan_nama: b.bahan?.nama, jumlah: Number(b.jumlah)
      }))
  };
}

/** Mengubah resep berarti membuat VERSI BARU, bukan mengedit yang lama. */
export async function simpanVersiResep(
  db: Db, produkId: number, baris: BarisResep[], catatan: string | null
): Promise<number> {
  const { data, error } = await db.rpc('simpan_resep_baru', {
    p_produk_id: produkId, p_baris: baris.map((b) => ({ peran: b.peran, bahan_id: b.peran === 'bean' ? null : b.bahan_id, jumlah: b.jumlah })), p_catatan: catatan
  });
  if (error) throw new Error(`Gagal menyimpan resep: ${error.message}`);
  return Number(data);
}

export async function hargaResep(db: Db, produkId: number) {
  const { data, error } = await db.from('v_harga_produk').select('bean_nama,bahan_bean_id,hpp,harga_jual').eq('produk_id', produkId);
  if (error) throw new Error(`Gagal memuat HPP: ${error.message}`);
  return (data ?? []).map((b) => ({ bean_nama: b.bean_nama as string | null, bahan_bean_id: b.bahan_bean_id as number | null, hpp: b.hpp === null ? null : Number(b.hpp), harga_jual: b.harga_jual === null ? null : Number(b.harga_jual) }));
}
