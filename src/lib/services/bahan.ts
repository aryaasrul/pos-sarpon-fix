import type { Db } from '$lib/server/supabase';

export type Bahan = {
  id: number; nama: string; jenis: 'bean' | 'non_bean' | 'barang';
  satuan: 'gram' | 'ml' | 'pcs'; lacak_stok: boolean; aktif: boolean;
  kelompok: string | null; roaster: string | null; proses: string | null;
  varian_id: number | null; varian_nama: string | null; varian_jenis: string | null;
};

export type LotBean = Bahan & { stok: number; harga_satuan: number | null };
export type BahanDenganHarga = Bahan & { harga_satuan: number | null; berlaku_dari: string | null };

export function tanggalJakarta(): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Jakarta', year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date());
}

export async function bahanDenganHarga(db: Db, jenis?: Bahan['jenis']): Promise<BahanDenganHarga[]> {
  const [bahan, harga] = await Promise.all([
    daftarBahan(db, jenis),
    db.from('bahan_harga').select('bahan_id,harga_satuan,berlaku_dari')
      .lte('berlaku_dari', tanggalJakarta()).order('berlaku_dari', { ascending: false })
  ]);
  if (harga.error) throw new Error(`Gagal memuat harga: ${harga.error.message}`);
  const peta = new Map<number, { harga_satuan: number; berlaku_dari: string }>();
  for (const h of harga.data ?? []) if (!peta.has(h.bahan_id)) peta.set(h.bahan_id, { harga_satuan: Number(h.harga_satuan), berlaku_dari: h.berlaku_dari });
  return bahan.map((b) => ({ ...b, harga_satuan: peta.get(b.id)?.harga_satuan ?? null, berlaku_dari: peta.get(b.id)?.berlaku_dari ?? null }));
}

export async function simpanNonBean(db: Db, isi: {
  id: number | null; nama: string; satuan: string; jumlahKemasan: number | null;
  hargaTotal: number | null; berlakuDari: string;
}): Promise<number> {
  const { data, error } = await db.rpc('simpan_bahan_non_bean', {
    p_bahan_id: isi.id, p_nama: isi.nama, p_satuan: isi.satuan,
    p_jumlah_kemasan: isi.jumlahKemasan, p_harga_total: isi.hargaTotal, p_berlaku_dari: isi.berlakuDari
  });
  if (error) throw new Error(error.message);
  return Number(data);
}

export async function daftarBahan(db: Db, jenis?: Bahan['jenis']): Promise<Bahan[]> {
  let q = db.from('bahan')
    .select('id, nama, jenis, satuan, lacak_stok, aktif, kelompok, roaster, proses, varian_id, bean_varian(nama, jenis)')
    .order('nama');
  if (jenis) q = q.eq('jenis', jenis);

  const { data, error } = await q;
  if (error) throw new Error(`Gagal memuat bahan: ${error.message}`);
  type Baris = Omit<Bahan, 'varian_nama' | 'varian_jenis'> & { bean_varian: { nama: string; jenis: string } | null };
  return ((data ?? []) as unknown as Baris[]).map(({ bean_varian, ...b }) => ({
    ...b, varian_nama: bean_varian?.nama ?? null, varian_jenis: bean_varian?.jenis ?? null
  }));
}

/** Lot bean beserta sisa stok dan harga per gram. */
export async function daftarLotBean(db: Db): Promise<LotBean[]> {
  const [bahan, stok, harga] = await Promise.all([
    daftarBahan(db, 'bean'),
    db.from('v_stok_bahan').select('id, stok'),
    // Lot bisa punya beberapa baris harga (ubah_lot_bean): ambil yang berlaku hari ini.
    db.from('bahan_harga').select('bahan_id, harga_satuan, berlaku_dari')
      .lte('berlaku_dari', tanggalJakarta()).order('berlaku_dari', { ascending: false })
  ]);

  if (stok.error)  throw new Error(`Gagal memuat stok: ${stok.error.message}`);
  if (harga.error) throw new Error(`Gagal memuat harga: ${harga.error.message}`);

  const petaStok  = new Map(stok.data.map((r) => [r.id, Number(r.stok)]));
  const petaHarga = new Map<number, number>();
  for (const r of harga.data) if (!petaHarga.has(r.bahan_id)) petaHarga.set(r.bahan_id, Number(r.harga_satuan));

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
    wadahId: number; varianId: number;
  }
): Promise<number> {
  const { data, error } = await db.rpc('catat_pembelian_bean', {
    p_nama: isi.nama, p_roaster: isi.roaster, p_proses: isi.proses,
    p_tgl_roast: isi.tglRoast, p_gram: isi.gram, p_harga_total: isi.hargaTotal,
    p_wadah_id: isi.wadahId, p_varian_id: isi.varianId
  });
  if (error) throw new Error(`Gagal mencatat pembelian: ${error.message}`);
  return data as number;
}
