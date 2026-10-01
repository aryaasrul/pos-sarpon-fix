import type { Db } from '$lib/server/supabase';

export type Bahan = {
  id: number; nama: string; jenis: 'bean' | 'non_bean' | 'barang';
  satuan: 'gram' | 'ml' | 'pcs'; lacak_stok: boolean; aktif: boolean;
  kelompok: string | null; roaster: string | null; proses: string | null;
};

export type LotBean = Bahan & { stok: number; harga_satuan: number | null };

export async function daftarBahan(db: Db, jenis?: Bahan['jenis']): Promise<Bahan[]> {
  let q = db.from('bahan')
    .select('id, nama, jenis, satuan, lacak_stok, aktif, kelompok, roaster, proses')
    .order('nama');
  if (jenis) q = q.eq('jenis', jenis);

  const { data, error } = await q;
  if (error) throw new Error(`Gagal memuat bahan: ${error.message}`);
  return data as Bahan[];
}

/** Lot bean beserta sisa stok dan harga per gram. */
export async function daftarLotBean(db: Db): Promise<LotBean[]> {
  const [bahan, stok, harga] = await Promise.all([
    daftarBahan(db, 'bean'),
    db.from('v_stok_bahan').select('id, stok'),
    db.from('bahan_harga').select('bahan_id, harga_satuan')
  ]);

  if (stok.error)  throw new Error(`Gagal memuat stok: ${stok.error.message}`);
  if (harga.error) throw new Error(`Gagal memuat harga: ${harga.error.message}`);

  const petaStok  = new Map(stok.data.map((r) => [r.id, Number(r.stok)]));
  const petaHarga = new Map(harga.data.map((r) => [r.bahan_id, Number(r.harga_satuan)]));

  return bahan.map((b) => ({
    ...b,
    stok: petaStok.get(b.id) ?? 0,
    harga_satuan: petaHarga.get(b.id) ?? null
  }));
}

export async function catatPembelianBean(
  db: Db,
  isi: {
    nama: string; roaster: string | null; proses: string | null;
    tglRoast: string | null; gram: number; hargaTotal: number;
    wadahId: number; kelompok: string | null;
  }
): Promise<number> {
  const { data, error } = await db.rpc('catat_pembelian_bean', {
    p_nama: isi.nama, p_roaster: isi.roaster, p_proses: isi.proses,
    p_tgl_roast: isi.tglRoast, p_gram: isi.gram, p_harga_total: isi.hargaTotal,
    p_wadah_id: isi.wadahId, p_kelompok: isi.kelompok
  });
  if (error) throw new Error(`Gagal mencatat pembelian: ${error.message}`);
  return data as number;
}
