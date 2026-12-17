import type { Db } from '$lib/server/supabase';
import type { BarisStokAwalBuku, FormStokAwalBean } from '$lib/domain/stok-awal';

export type BukuStokAwal = {
  bahan_id: number; judul: string; penulis: string | null; stok: number; adaRiwayat: boolean;
};

/** Lot bean yang sudah ada di rak saat peralihan. Tidak menulis kas. */
export async function catatStokAwalBean(db: Db, isi: FormStokAwalBean): Promise<number> {
  const { data, error } = await db.rpc('catat_stok_awal_bean', {
    p_nama: isi.nama, p_roaster: isi.roaster, p_proses: isi.proses, p_tgl_roast: isi.tglRoast,
    p_varian_id: isi.varianId, p_gram: isi.gram, p_harga_per_gram: isi.hargaPerGram
  });
  if (error) throw new Error(error.message);
  return data as number;
}

/** Semua-atau-tidak-sama-sekali; mengembalikan jumlah buku yang tersimpan. */
export async function catatStokAwalBuku(db: Db, baris: BarisStokAwalBuku[]): Promise<number> {
  const { data, error } = await db.rpc('catat_stok_awal_buku', { p_baris: baris });
  if (error) throw new Error(error.message);
  return data as number;
}

// PostgREST memotong setiap respons di max_rows (1000, supabase/config.toml), jadi
// daftar yang bisa lebih panjang diambil per halaman sampai halaman terakhir tidak penuh.
const HALAMAN = 1000;
// .in() masuk ke URL; potongan id kecil menjaga panjang URL tetap aman.
const POTONGAN_ID = 200;

async function ambilSemua<T>(
  ambil: (dari: number, sampai: number) => PromiseLike<{ data: T[] | null; error: { message: string } | null }>
): Promise<T[]> {
  const semua: T[] = [];
  for (let dari = 0; ; dari += HALAMAN) {
    const { data, error } = await ambil(dari, dari + HALAMAN - 1);
    if (error) throw new Error(error.message);
    semua.push(...(data ?? []));
    if ((data ?? []).length < HALAMAN) return semua;
  }
}

/** Buku aktif + tanda apakah sudah punya gerakan stok (stok awal hanya untuk yang belum). */
export async function daftarBukuStokAwal(db: Db): Promise<BukuStokAwal[]> {
  const buku = await ambilSemua((dari, sampai) => db.from('v_buku')
    .select('bahan_id, judul, penulis, stok')
    .eq('aktif', true)
    .order('judul').order('bahan_id')
    .range(dari, sampai)
  ).catch((e: Error) => { throw new Error(`Gagal memuat buku: ${e.message}`); });

  const ids = buku.map((b) => b.bahan_id as number);
  const beriwayat = new Set<number>();
  for (let i = 0; i < ids.length; i += POTONGAN_ID) {
    const potongan = ids.slice(i, i + POTONGAN_ID);
    const gerakan = await ambilSemua((dari, sampai) => db.from('stok_gerakan')
      .select('bahan_id')
      .in('bahan_id', potongan)
      .order('id')
      .range(dari, sampai)
    ).catch((e: Error) => { throw new Error(`Gagal memuat riwayat stok: ${e.message}`); });
    for (const g of gerakan) beriwayat.add(g.bahan_id);
  }

  return buku.map((b) => ({
    bahan_id: b.bahan_id as number, judul: b.judul as string, penulis: b.penulis,
    stok: Number(b.stok ?? 0), adaRiwayat: beriwayat.has(b.bahan_id as number)
  }));
}
