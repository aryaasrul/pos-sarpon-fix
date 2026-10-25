import type { Db } from '$lib/server/supabase';

export type BarisStok = {
  id: number; nama: string; satuan: 'gram' | 'ml' | 'pcs';
  jenis: 'bean' | 'non_bean' | 'barang';
  stok: number; ambang_stok: number | null;
};

export type Gerakan = {
  id: number; jenis: string; jumlah: number;
  catatan: string | null; terjadi_pada: string;
  ref_tabel: string | null; ref_id: number | null;
};

export async function daftarStok(db: Db): Promise<BarisStok[]> {
  const [stok, bahan] = await Promise.all([
    db.from('v_stok_bahan').select('id, nama, satuan, stok'),
    db.from('bahan').select('id, jenis, ambang_stok').eq('aktif', true)
  ]);
  if (stok.error)  throw new Error(`Gagal memuat stok: ${stok.error.message}`);
  if (bahan.error) throw new Error(`Gagal memuat bahan: ${bahan.error.message}`);

  const peta = new Map(bahan.data.map((b) => [b.id, b]));

  return stok.data
    .flatMap((s) => {
      if (s.id === null || s.nama === null) throw new Error('Data stok tidak memiliki identitas bahan');
      const b = peta.get(s.id);
      if (!b) return [];
      return [{
      id: s.id, nama: s.nama, satuan: s.satuan as BarisStok['satuan'],
      jenis: b.jenis as BarisStok['jenis'],
      stok: Number(s.stok),
      ambang_stok: b.ambang_stok === null ? null : Number(b.ambang_stok)
      }];
    })
    .sort((a, b) => a.nama.localeCompare(b.nama, 'id'));
}

export async function stokMenipis(db: Db): Promise<BarisStok[]> {
  const { data, error } = await db.from('v_stok_menipis')
    .select('id, nama, satuan, stok, ambang_stok');
  if (error) throw new Error(`Gagal memuat peringatan stok: ${error.message}`);
  return data.map((r) => {
    if (r.id === null || r.nama === null) throw new Error('Peringatan stok tidak memiliki identitas bahan');
    return {
    id: r.id, nama: r.nama, satuan: r.satuan as BarisStok['satuan'],
    jenis: 'bean' as const,
    stok: Number(r.stok), ambang_stok: Number(r.ambang_stok)
    };
  });
}

export async function gerakanBahan(
  db: Db, bahanId: number, batas = 100
): Promise<Gerakan[]> {
  const { data, error } = await db.from('stok_gerakan')
    .select('id, jenis, jumlah, catatan, terjadi_pada, ref_tabel, ref_id')
    .eq('bahan_id', bahanId)
    .order('terjadi_pada', { ascending: false })
    .limit(batas);
  if (error) throw new Error(`Gagal memuat riwayat stok: ${error.message}`);
  return data.map((g) => ({ ...g, jumlah: Number(g.jumlah) }));
}

/** Mengirim jumlah FISIK hasil timbang. RPC yang menghitung selisihnya. */
export async function catatOpname(
  db: Db, bahanId: number, jumlahFisik: number, catatan: string | null
): Promise<number> {
  const { data, error } = await db.rpc('catat_opname', {
    p_bahan_id: bahanId, p_jumlah_fisik: jumlahFisik, p_catatan: catatan
  });
  if (error) throw new Error(`Gagal mencatat opname: ${error.message}`);
  return Number(data);
}

/** Mengirim jumlah POSITIF. Arah keluar ditentukan RPC. */
export async function catatKeluar(
  db: Db, bahanId: number, jumlah: number,
  jenis: 'waste' | 'sample', catatan: string | null
): Promise<void> {
  const { error } = await db.rpc('catat_keluar_stok', {
    p_bahan_id: bahanId, p_jumlah: jumlah, p_jenis: jenis, p_catatan: catatan
  });
  if (error) throw new Error(`Gagal mencatat ${jenis}: ${error.message}`);
}
