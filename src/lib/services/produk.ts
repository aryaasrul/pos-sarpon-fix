import type { Db } from '$lib/server/supabase';

export type Produk = {
  id: number; nama: string; kategori: string; aktif: boolean;
  harga_mode: 'turunan' | 'tetap'; harga_tetap: number | null;
  margin: number; pembulatan: number; biaya_lain: number;
};

// Buku juga tersimpan di tabel produk (kategori 'buku', lihat v_buku), tetapi
// dikelola di tab Buku; tab Produk hanya untuk menu kopi & minuman.
export async function daftarProduk(db: Db): Promise<Produk[]> {
  const { data, error } = await db.from('produk')
    .select('id, nama, kategori, aktif, harga_mode, harga_tetap, margin, pembulatan, biaya_lain')
    .neq('kategori', 'buku')
    .order('kategori').order('nama');
  if (error) throw new Error(`Gagal memuat produk: ${error.message}`);
  return data as Produk[];
}

export async function simpanProduk(
  db: Db,
  isi: Omit<Produk, 'id'>
): Promise<number> {
  const { data, error } = await db.from('produk')
    .upsert(isi).select('id').single();
  if (error) throw new Error(`Gagal menyimpan produk: ${error.message}`);
  return (data as { id: number }).id;
}

export async function aturHargaProduk(db: Db, id: number, isi: { biaya_lain: number; margin: number; pembulatan: number }) {
  const { error } = await db.from('produk').update(isi).eq('id', id).select('id').single();
  if (error) throw new Error(`Gagal menyimpan pengaturan harga: ${error.message}`);
}
