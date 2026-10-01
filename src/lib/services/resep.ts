import type { Db } from '$lib/server/supabase';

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
    .lte('berlaku_dari', new Date().toISOString().slice(0, 10))
    .order('berlaku_dari', { ascending: false })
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
  const { data: terakhir } = await db.from('resep_versi')
    .select('versi').eq('produk_id', produkId)
    .order('versi', { ascending: false }).limit(1).maybeSingle();

  const versiBaru = (terakhir?.versi ?? 0) + 1;

  const { data: versi, error: e1 } = await db.from('resep_versi')
    .insert({
      produk_id: produkId, versi: versiBaru,
      berlaku_dari: new Date().toISOString().slice(0, 10), catatan
    })
    .select('id').single();
  if (e1) throw new Error(`Gagal membuat versi resep: ${e1.message}`);

  const { error: e2 } = await db.from('resep_baris').insert(
    baris.map((b) => ({
      resep_versi_id: versi.id, peran: b.peran,
      bahan_id: b.peran === 'bean' ? null : b.bahan_id, jumlah: b.jumlah
    }))
  );
  if (e2) throw new Error(`Gagal menyimpan baris resep: ${e2.message}`);

  return versi.id;
}
