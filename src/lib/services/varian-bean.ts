import type { Db } from '$lib/server/supabase';
import type { BarisMenuBean, FormUbahLot, FormVarian, JenisVarian, Varian } from '$lib/domain/varian-bean';
import { tanggalJakarta } from './bahan';

export type MenuBean = { varian_id: number; nama: string; jenis: JenisVarian; aktif: boolean; gram: number };
export type LotDetail = {
  id: number; nama: string; varian_id: number | null; roaster: string | null; proses: string | null;
  tgl_roast: string | null; aktif: boolean; harga_satuan: number | null;
};

export async function daftarVarian(db: Db, opsi: { aktifSaja?: boolean } = {}): Promise<Varian[]> {
  let q = db.from('bean_varian').select('id, nama, jenis, aktif').order('jenis').order('nama');
  if (opsi.aktifSaja) q = q.eq('aktif', true);
  const { data, error } = await q;
  if (error) throw new Error(`Gagal memuat varian: ${error.message}`);
  return (data ?? []) as Varian[];
}

export async function simpanVarian(db: Db, isi: FormVarian): Promise<number> {
  const { data, error } = await db.rpc('simpan_varian_bean', {
    p_id: isi.id, p_nama: isi.nama, p_jenis: isi.jenis, p_aktif: isi.aktif
  });
  if (error) throw new Error(error.code === '23505' ? 'Nama varian sudah dipakai' : error.message);
  return Number(data);
}

/** Daftar bean satu menu beserta takarannya, termasuk varian yang sudah nonaktif. */
export async function daftarMenuBean(db: Db, produkId: number): Promise<MenuBean[]> {
  const { data, error } = await db.from('menu_bean')
    .select('varian_id, gram, bean_varian(nama, jenis, aktif)')
    .eq('produk_id', produkId);
  if (error) throw new Error(`Gagal memuat daftar bean: ${error.message}`);
  type Baris = { varian_id: number; gram: number | string; bean_varian: { nama: string; jenis: JenisVarian; aktif: boolean } | null };
  return ((data ?? []) as unknown as Baris[]).map((b) => ({
    varian_id: b.varian_id, nama: b.bean_varian?.nama ?? '', jenis: b.bean_varian?.jenis ?? 'lainnya',
    aktif: b.bean_varian?.aktif ?? false, gram: Number(b.gram)
  }));
}

/** Mengganti seluruh daftar bean menu; daftar kosong mengosongkan menu dari Kasir. */
export async function aturMenuBean(db: Db, produkId: number, baris: BarisMenuBean[]): Promise<number> {
  const { data, error } = await db.rpc('atur_menu_bean', { p_produk_id: produkId, p_baris: baris });
  if (error) throw new Error(error.message);
  return Number(data);
}

export async function ambilLot(db: Db, id: number): Promise<LotDetail | null> {
  const { data, error } = await db.from('bahan')
    .select('id, nama, varian_id, roaster, proses, tgl_roast, aktif')
    .eq('id', id).eq('jenis', 'bean').maybeSingle();
  if (error) throw new Error(`Gagal memuat lot: ${error.message}`);
  if (!data) return null;
  const harga = await db.from('bahan_harga').select('harga_satuan')
    .eq('bahan_id', id).lte('berlaku_dari', tanggalJakarta())
    .order('berlaku_dari', { ascending: false }).limit(1).maybeSingle();
  if (harga.error) throw new Error(`Gagal memuat harga: ${harga.error.message}`);
  return { ...(data as Omit<LotDetail, 'harga_satuan'>), harga_satuan: harga.data ? Number(harga.data.harga_satuan) : null };
}

export async function ubahLot(db: Db, isi: FormUbahLot): Promise<void> {
  const { error } = await db.rpc('ubah_lot_bean', {
    p_lot_id: isi.id, p_nama: isi.nama, p_varian_id: isi.varianId, p_roaster: isi.roaster,
    p_proses: isi.proses, p_tgl_roast: isi.tglRoast, p_harga_per_gram: isi.hargaPerGram, p_aktif: isi.aktif
  });
  if (error) throw new Error(error.message);
}
