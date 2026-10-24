import type { Db } from '$lib/server/supabase';
import type { FormBuku, FormPembelian } from '$lib/domain/buku';

export type Buku = {
  produk_id: number; bahan_id: number; judul: string; penulis: string | null;
  isbn: string | null; harga_beli: number | null; harga_jual: number;
  stok: number; aktif: boolean;
};

/** Semua buku, termasuk yang nonaktif; pemanggil yang menyaring. */
export async function daftarBuku(db: Db): Promise<Buku[]> {
  const { data, error } = await db.from('v_buku')
    .select('produk_id, bahan_id, judul, penulis, isbn, harga_beli, harga_jual, stok, aktif')
    .order('judul');
  if (error) throw new Error(`Gagal memuat buku: ${error.message}`);
  return data.map((r) => {
    if (r.produk_id === null || r.bahan_id === null || r.judul === null || r.harga_jual === null) {
      throw new Error('Data buku tidak lengkap');
    }
    return {
      produk_id: r.produk_id, bahan_id: r.bahan_id, judul: r.judul,
      penulis: r.penulis, isbn: r.isbn,
      harga_beli: r.harga_beli === null ? null : Number(r.harga_beli),
      harga_jual: Number(r.harga_jual), stok: Number(r.stok ?? 0), aktif: r.aktif === true
    };
  });
}

export async function simpanBuku(db: Db, isi: FormBuku): Promise<number> {
  const { data, error } = await db.rpc('simpan_buku', {
    p_judul: isi.judul, p_penulis: isi.penulis, p_isbn: isi.isbn,
    p_harga_beli: isi.hargaBeli, p_harga_jual: isi.hargaJual,
    p_buku_id: isi.id, p_aktif: isi.aktif
  });
  if (error) {
    if (error.code === '23505' && error.message.includes('bahan_isbn_unik')) throw new Error('ISBN sudah dipakai buku lain');
    throw new Error(error.message);
  }
  return Number(data);
}

export async function catatPembelianBuku(db: Db, isi: FormPembelian): Promise<number> {
  const { data, error } = await db.rpc('catat_pembelian_buku', {
    p_buku_id: isi.bukuId, p_jumlah: isi.jumlah, p_harga_total: isi.hargaTotal,
    p_wadah_id: isi.wadahId, p_client_request_id: isi.kunci
  });
  if (error) {
    if (error.code === '23505' && error.message.includes('client_request_id')) {
      throw new Error('Pembelian ini sudah tercatat. Periksa stok di daftar buku sebelum mencatat lagi.');
    }
    throw new Error(error.message);
  }
  return Number(data);
}
