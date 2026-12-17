import type { Hasil } from './buku';

export type JenisVarian = 'espresso' | 'filter' | 'lainnya';
export type Varian = { id: number; nama: string; jenis: JenisVarian; aktif: boolean };
export type FormVarian = { id: number | null; nama: string; jenis: JenisVarian; aktif: boolean };
export type BarisMenuBean = { varian_id: number; gram: number };
export type FormUbahLot = {
  id: number; nama: string; varianId: number; roaster: string | null; proses: string | null;
  tglRoast: string | null; hargaPerGram: number; aktif: boolean;
};

export const JENIS_VARIAN: readonly JenisVarian[] = ['espresso', 'filter', 'lainnya'];
export const LABEL_JENIS: Record<JenisVarian, string> = { espresso: 'Espresso', filter: 'Filter', lainnya: 'Lainnya' };

const BATAS = 100_000_000_000;
const TANGGAL = /^\d{4}-\d{2}-\d{2}$/;
const teks = (d: FormData, k: string) => String(d.get(k) ?? '').trim();
const salah = (pesan: string): { ok: false; pesan: string } => ({ ok: false, pesan });
const idPositif = (s: string): number | null => {
  const n = Number(s);
  return s !== '' && Number.isSafeInteger(n) && n > 0 ? n : null;
};

/** Isian `varian_id` (select di form lot); null bila belum dipilih. */
export function bacaVarianId(d: FormData): number | null {
  return idPositif(teks(d, 'varian_id'));
}

export function bacaFormVarian(d: FormData): Hasil<FormVarian> {
  const nama = teks(d, 'nama');
  if (!nama) return salah('Nama varian wajib diisi');
  if (nama.length > 100) return salah('Nama varian terlalu panjang (maksimal 100 karakter)');
  const jenis = teks(d, 'jenis') as JenisVarian;
  if (!JENIS_VARIAN.includes(jenis)) return salah('Pilih jenis varian');
  return { ok: true, nilai: { id: idPositif(teks(d, 'id')), nama, jenis, aktif: d.get('aktif') !== null } };
}

/** Satu isian `gram_<varian_id>` per varian. Kosong berarti varian itu tidak dipakai menu. */
export function bacaFormMenuBean(d: FormData): Hasil<BarisMenuBean[]> {
  const baris: BarisMenuBean[] = [];
  for (const [kunci, nilai] of d.entries()) {
    const cocok = /^gram_(\d+)$/.exec(kunci);
    if (!cocok) continue;
    const mentah = String(nilai).trim();
    if (mentah === '') continue;
    const gram = Number(mentah);
    if (!Number.isFinite(gram) || gram <= 0 || gram >= 1000) return salah('Takaran harus lebih dari nol');
    baris.push({ varian_id: Number(cocok[1]), gram });
  }
  return { ok: true, nilai: baris };
}

export function bacaFormUbahLot(d: FormData): Hasil<FormUbahLot> {
  const id = idPositif(teks(d, 'id'));
  if (id === null) return salah('Lot tidak dikenal');
  const nama = teks(d, 'nama');
  if (!nama) return salah('Nama lot wajib diisi');
  if (nama.length > 200) return salah('Nama lot terlalu panjang (maksimal 200 karakter)');
  const varianId = bacaVarianId(d);
  if (varianId === null) return salah('Pilih varian bean');
  const harga = teks(d, 'harga_per_gram');
  const hargaPerGram = harga === '' ? NaN : Number(harga);
  if (!Number.isFinite(hargaPerGram) || hargaPerGram <= 0 || hargaPerGram >= BATAS) {
    return salah('Harga per gram harus lebih dari nol');
  }
  const tglRoast = teks(d, 'tgl_roast') || null;
  if (tglRoast !== null && (!TANGGAL.test(tglRoast) || Number.isNaN(Date.parse(tglRoast)))) {
    return salah('Tanggal roast tidak valid');
  }
  return { ok: true, nilai: {
    id, nama, varianId, roaster: teks(d, 'roaster') || null, proses: teks(d, 'proses') || null,
    tglRoast, hargaPerGram, aktif: d.get('aktif') !== null
  } };
}
