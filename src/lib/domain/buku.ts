export type Hasil<T> = { ok: true; nilai: T } | { ok: false; pesan: string };

export type FormBuku = {
  id: number | null; judul: string; penulis: string | null; isbn: string | null;
  hargaBeli: number | null; hargaJual: number; aktif: boolean | null;
};
export type FormPembelian = {
  bukuId: number; jumlah: number; hargaTotal: number; wadahId: number; kunci: string;
};

const BATAS_HARGA = 100_000_000_000; // jauh di bawah batas numeric(14,2)
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const teks = (d: FormData, k: string) => String(d.get(k) ?? '').trim();
const idPositif = (n: number) => Number.isSafeInteger(n) && n > 0;
const hargaValid = (n: number) => Number.isFinite(n) && n >= 0 && n < BATAS_HARGA;
const salah = (pesan: string): { ok: false; pesan: string } => ({ ok: false, pesan });

export function bacaFormBuku(d: FormData): Hasil<FormBuku> {
  const judul = teks(d, 'judul');
  if (!judul) return salah('Judul wajib diisi');
  if (judul.length > 200) return salah('Judul terlalu panjang (maksimal 200 karakter)');

  const idMentah = teks(d, 'id');
  const id = idMentah === '' ? null : Number(idMentah);
  if (id !== null && !idPositif(id)) return salah('Buku tidak valid');

  const hargaJual = teks(d, 'harga_jual') === '' ? NaN : Number(teks(d, 'harga_jual'));
  if (!hargaValid(hargaJual)) return salah('Harga jual harus berupa angka 0 atau lebih');

  const beliMentah = teks(d, 'harga_beli');
  let hargaBeli: number | null = null;
  if (beliMentah === '') {
    if (id === null) return salah('Harga beli wajib diisi untuk buku baru');
  } else {
    hargaBeli = Number(beliMentah);
    if (!hargaValid(hargaBeli)) return salah('Harga beli harus berupa angka 0 atau lebih');
  }

  const aktifMentah = teks(d, 'aktif');
  const aktif = aktifMentah === 'ya' ? true : aktifMentah === 'tidak' ? false : null;

  return { ok: true, nilai: {
    id, judul, penulis: teks(d, 'penulis') || null, isbn: teks(d, 'isbn') || null,
    hargaBeli, hargaJual, aktif
  } };
}

export function bacaFormPembelian(d: FormData): Hasil<FormPembelian> {
  const bukuId = Number(teks(d, 'buku_id'));
  if (!idPositif(bukuId)) return salah('Buku tidak valid');
  const jumlah = Number(teks(d, 'jumlah'));
  if (!Number.isInteger(jumlah) || jumlah <= 0 || jumlah > 100_000) {
    return salah('Jumlah harus bilangan bulat antara 1 dan 100.000');
  }
  const hargaTotal = teks(d, 'harga_total') === '' ? NaN : Number(teks(d, 'harga_total'));
  if (!hargaValid(hargaTotal) || hargaTotal === 0) return salah('Total harga harus lebih dari nol');
  const wadahId = Number(teks(d, 'wadah_id'));
  if (!idPositif(wadahId)) return salah('Wadah pembayaran wajib dipilih');
  const kunci = teks(d, 'kunci');
  if (!UUID.test(kunci)) return salah('Kunci pembelian tidak valid, muat ulang halaman');
  return { ok: true, nilai: { bukuId, jumlah, hargaTotal, wadahId, kunci } };
}
