import type { Db } from '$lib/server/supabase';

export type SaldoWadah = {
  id: number; nama: string; jenis: 'tunai' | 'bank' | 'ewallet'; saldo: number;
};

export type Kategori = {
  kode: string; nama: string;
  tipe_akun: 'pendapatan' | 'persediaan' | 'beban' | 'ekuitas' | 'transfer';
  arah: 'masuk' | 'keluar' | 'dua_arah';
};

export type GerakanKas = {
  id: number; jumlah: number; kategori_kode: string;
  catatan: string | null; terjadi_pada: string;
  kas_wadah: { nama: string } | null;
  kas_kategori: { nama: string; tipe_akun: string } | null;
};

/** Saldo lewat RPC owner-only (Task 0). JANGAN baca v_saldo_kas langsung. */
export async function saldoKas(db: Db): Promise<SaldoWadah[]> {
  const { data, error } = await db.rpc('saldo_kas');
  if (error) throw new Error(`Gagal memuat saldo: ${error.message}`);
  return (data as SaldoWadah[]).map((w) => ({ ...w, saldo: Number(w.saldo) }));
}

/** Transfer dikeluarkan dari daftar: harus lewat form transfer, bukan form catat kas. */
export async function daftarKategori(db: Db): Promise<Kategori[]> {
  const { data, error } = await db.from('kas_kategori')
    .select('kode, nama, tipe_akun, arah')
    .neq('kode', 'transfer')
    .neq('kode', 'penjualan')
    .neq('kode', 'selisih_kas')
    .order('tipe_akun').order('nama');
  if (error) throw new Error(`Gagal memuat kategori: ${error.message}`);
  return data as Kategori[];
}

export async function gerakanKas(db: Db, batas = 100): Promise<GerakanKas[]> {
  const { data, error } = await db.from('kas_gerakan')
    .select(`id, jumlah, kategori_kode, catatan, terjadi_pada,
             kas_wadah(nama), kas_kategori(nama, tipe_akun)`)
    .order('terjadi_pada', { ascending: false })
    .limit(batas);
  if (error) throw new Error(`Gagal memuat gerakan kas: ${error.message}`);
  return data.map((g) => ({ ...g, jumlah: Number(g.jumlah) }));
}

/** Jumlah SELALU positif. Arah ditentukan kategori di dalam RPC. */
export async function catatKas(
  db: Db, wadahId: number, kategori: string, jumlah: number, catatan: string | null
): Promise<void> {
  const { error } = await db.rpc('catat_kas', {
    p_wadah_id: wadahId, p_kategori: kategori, p_jumlah: jumlah, p_catatan: catatan
  });
  if (error) throw new Error(`Gagal mencatat kas: ${error.message}`);
}

export async function transferKas(
  db: Db, dari: number, ke: number, jumlah: number, catatan: string | null
): Promise<void> {
  const { error } = await db.rpc('transfer_kas', {
    p_dari: dari, p_ke: ke, p_jumlah: jumlah, p_catatan: catatan
  });
  if (error) throw new Error(`Gagal memindahkan kas: ${error.message}`);
}

export async function tutupKasir(
  db: Db, wadahId: number, saldoFisik: number, catatan: string | null
): Promise<number> {
  // K-3.1: tanggal diambil server-side (WIB) di dalam RPC — tidak dikirim client.
  const { data, error } = await db.rpc('tutup_kasir_harian', {
    p_wadah_id: wadahId, p_saldo_fisik: saldoFisik, p_catatan: catatan
  });
  if (error) throw new Error(`Gagal menutup kasir: ${error.message}`);
  return Number(data);
}

/** Modal masuk vs prive — menjawab "modal sudah balik berapa". */
export async function ringkasEkuitas(
  db: Db
): Promise<{ modal: number; prive: number; selisih: number }> {
  const { data, error } = await db.from('kas_gerakan')
    .select('kategori_kode, jumlah')
    .in('kategori_kode', ['modal_masuk', 'prive']);
  if (error) throw new Error(`Gagal memuat ekuitas: ${error.message}`);

  let modal = 0, prive = 0;
  for (const g of data) {
    if (g.kategori_kode === 'modal_masuk') modal += Number(g.jumlah);
    else prive += Math.abs(Number(g.jumlah));
  }
  return { modal, prive, selisih: modal - prive };
}

/** Wadah baru + saldo awal (kategori saldo_awal) dalam satu RPC. */
export async function buatWadahKas(
  db: Db, isi: { nama: string; jenis: SaldoWadah['jenis']; saldoAwal: number }
): Promise<number> {
  const { data, error } = await db.rpc('buat_wadah_kas', {
    p_nama: isi.nama, p_jenis: isi.jenis, p_saldo_awal: isi.saldoAwal
  });
  if (error) {
    if (error.code === '23505') throw new Error('Nama wadah sudah dipakai');
    throw new Error(error.message);
  }
  return data as number;
}
