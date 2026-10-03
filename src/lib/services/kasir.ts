import type { Db } from '$lib/server/supabase';

export type BarisMenu = {
  produk_id: number; produk_nama: string;
  bahan_bean_id: number | null; bean_nama: string | null;
  hpp: number; harga_jual: number;
};

export type Wadah = { id: number; nama: string; jenis: 'tunai' | 'bank' | 'ewallet' };

/** Harga TIDAK PERNAH dihitung di TypeScript. Selalu dari view ini. */
export async function papanMenu(db: Db): Promise<BarisMenu[]> {
  const { data, error } = await db.from('v_harga_produk')
    .select('produk_id, produk_nama, bahan_bean_id, bean_nama, hpp, harga_jual')
    .order('produk_nama');
  if (error) throw new Error(`Gagal memuat menu: ${error.message}`);
  return (data as BarisMenu[]).filter((b) => b.hpp !== null && b.harga_jual !== null).map((b) => ({
    ...b, hpp: Number(b.hpp), harga_jual: Number(b.harga_jual)
  }));
}

export async function daftarWadah(db: Db): Promise<Wadah[]> {
  const { data, error } = await db.from('kas_wadah')
    .select('id, nama, jenis').eq('aktif', true).order('id');
  if (error) throw new Error(`Gagal memuat wadah kas: ${error.message}`);
  return data as Wadah[];
}
