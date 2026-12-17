import type { Hasil } from './buku';
import { bacaVarianId } from './varian-bean';

export type FormStokAwalBean = {
  nama: string; roaster: string | null; proses: string | null; tglRoast: string | null;
  varianId: number; gram: number; hargaPerGram: number;
};
export type BarisStokAwalBuku = { bahan_id: number; jumlah: number };
export type JenisWadah = 'tunai' | 'bank' | 'ewallet';
export type FormWadah = { nama: string; jenis: JenisWadah; saldoAwal: number };

const BATAS = 100_000_000_000; // jauh di bawah batas numeric(14,2)
const TANGGAL = /^\d{4}-\d{2}-\d{2}$/;
const JENIS_WADAH: readonly JenisWadah[] = ['tunai', 'bank', 'ewallet'];

const teks = (d: FormData, k: string) => String(d.get(k) ?? '').trim();
const angka = (s: string) => (s === '' ? NaN : Number(s));
const salah = (pesan: string): { ok: false; pesan: string } => ({ ok: false, pesan });

export function bacaFormStokAwalBean(d: FormData): Hasil<FormStokAwalBean> {
  const nama = teks(d, 'nama');
  if (!nama) return salah('Nama lot wajib diisi');
  if (nama.length > 200) return salah('Nama lot terlalu panjang (maksimal 200 karakter)');

  const varianId = bacaVarianId(d);
  if (varianId === null) return salah('Pilih varian bean');

  const gram = angka(teks(d, 'gram'));
  if (!Number.isFinite(gram) || gram <= 0 || gram >= BATAS) return salah('Gram harus lebih dari nol');

  const hargaPerGram = angka(teks(d, 'harga_per_gram'));
  if (!Number.isFinite(hargaPerGram) || hargaPerGram <= 0 || hargaPerGram >= BATAS) {
    return salah('Harga per gram harus lebih dari nol');
  }

  const tglRoast = teks(d, 'tgl_roast') || null;
  if (tglRoast !== null && (!TANGGAL.test(tglRoast) || Number.isNaN(Date.parse(tglRoast)))) {
    return salah('Tanggal roast tidak valid');
  }

  return { ok: true, nilai: {
    nama, roaster: teks(d, 'roaster') || null, proses: teks(d, 'proses') || null,
    tglRoast, varianId, gram, hargaPerGram
  } };
}

/** Satu isian `jumlah_<bahan_id>` per buku. Kosong atau 0 berarti buku itu dilewati. */
export function bacaFormStokAwalBuku(d: FormData): Hasil<BarisStokAwalBuku[]> {
  const baris: BarisStokAwalBuku[] = [];
  for (const [kunci, nilai] of d.entries()) {
    const cocok = /^jumlah_(\d+)$/.exec(kunci);
    if (!cocok) continue;
    const mentah = String(nilai).trim();
    if (mentah === '') continue;
    const jumlah = Number(mentah);
    if (!Number.isSafeInteger(jumlah) || jumlah < 0) {
      return salah('Jumlah harus bilangan bulat 0 atau lebih');
    }
    if (jumlah === 0) continue;
    baris.push({ bahan_id: Number(cocok[1]), jumlah });
  }
  if (baris.length === 0) return salah('Isi minimal satu jumlah');
  return { ok: true, nilai: baris };
}

export function bacaFormWadah(d: FormData): Hasil<FormWadah> {
  const nama = teks(d, 'nama');
  if (!nama) return salah('Nama wadah wajib diisi');
  if (nama.length > 100) return salah('Nama wadah terlalu panjang (maksimal 100 karakter)');

  const jenis = teks(d, 'jenis') as JenisWadah;
  if (!JENIS_WADAH.includes(jenis)) return salah('Jenis wadah tidak dikenal');

  const saldoMentah = teks(d, 'saldo_awal');
  const saldoAwal = saldoMentah === '' ? 0 : Number(saldoMentah);
  if (!Number.isFinite(saldoAwal) || saldoAwal < 0 || saldoAwal >= BATAS) {
    return salah('Saldo awal harus angka 0 atau lebih');
  }

  return { ok: true, nilai: { nama, jenis, saldoAwal } };
}
