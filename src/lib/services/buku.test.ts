import { describe, expect, it, vi } from 'vitest';
import { catatPembelianBuku, daftarBuku, simpanBuku } from './buku';

const rpc = (hasil: { data?: unknown; error?: { code?: string; message: string } | null }) =>
  ({ rpc: vi.fn().mockResolvedValue({ data: hasil.data ?? null, error: hasil.error ?? null }) });

describe('simpanBuku', () => {
  const isi = { id: null, judul: 'J', penulis: null, isbn: '9', hargaBeli: 10, hargaJual: 20, aktif: null };
  it('memanggil simpan_buku dengan parameter yang dipetakan', async () => {
    const db = rpc({ data: 5 });
    expect(await simpanBuku(db as never, isi)).toBe(5);
    expect(db.rpc).toHaveBeenCalledWith('simpan_buku', {
      p_judul: 'J', p_penulis: null, p_isbn: '9', p_harga_beli: 10, p_harga_jual: 20,
      p_buku_id: null, p_aktif: null
    });
  });
  it('menerjemahkan ISBN ganda', async () => {
    const db = rpc({ error: { code: '23505', message: 'duplicate key ... bahan_isbn_unik' } });
    await expect(simpanBuku(db as never, isi)).rejects.toThrow('ISBN sudah dipakai buku lain');
  });
  it('23505 selain ISBN tidak disebut ISBN', async () => {
    const pesan = 'duplicate key value violates unique constraint "bahan_pkey"';
    const db = rpc({ error: { code: '23505', message: pesan } });
    const galat = (await simpanBuku(db as never, isi).catch((e) => e)) as Error;
    expect(galat.message).toBe(pesan);
    expect(galat.message).not.toContain('ISBN');
  });
  it('meneruskan pesan error lain', async () => {
    const db = rpc({ error: { code: 'P0020', message: 'Buku tidak ditemukan' } });
    await expect(simpanBuku(db as never, isi)).rejects.toThrow('Buku tidak ditemukan');
  });
});

describe('catatPembelianBuku', () => {
  it('memanggil catat_pembelian_buku dengan kunci idempotensi', async () => {
    const db = rpc({ data: 9 });
    const id = await catatPembelianBuku(db as never, { bukuId: 7, jumlah: 10, hargaTotal: 500000, wadahId: 1, kunci: 'k' });
    expect(id).toBe(9);
    expect(db.rpc).toHaveBeenCalledWith('catat_pembelian_buku', {
      p_buku_id: 7, p_jumlah: 10, p_harga_total: 500000, p_wadah_id: 1, p_client_request_id: 'k'
    });
  });
  const isiBeli = { bukuId: 7, jumlah: 1, hargaTotal: 1, wadahId: 1, kunci: 'k' };
  it('menerjemahkan kunci idempotensi ganda', async () => {
    const db = rpc({ error: { code: '23505', message: 'duplicate key ... "stok_gerakan_client_request_id_key"' } });
    await expect(catatPembelianBuku(db as never, isiBeli))
      .rejects.toThrow('Pembelian ini sudah tercatat. Periksa stok di daftar buku sebelum mencatat lagi.');
  });
  it('23505 constraint lain meneruskan pesan asli', async () => {
    const db = rpc({ error: { code: '23505', message: 'duplicate key ... "lain_key"' } });
    await expect(catatPembelianBuku(db as never, isiBeli)).rejects.toThrow('duplicate key ... "lain_key"');
  });
  it('meneruskan pesan error', async () => {
    const db = rpc({ error: { code: 'P0004', message: 'Jumlah harus lebih dari nol' } });
    await expect(catatPembelianBuku(db as never, { bukuId: 7, jumlah: 1, hargaTotal: 1, wadahId: 1, kunci: 'k' }))
      .rejects.toThrow('Jumlah harus lebih dari nol');
  });
});

describe('daftarBuku', () => {
  const dari = (data: unknown[], error: { message: string } | null = null) => ({
    from: vi.fn().mockReturnValue({ select: () => ({ order: async () => ({ data, error }) }) })
  });
  it('mengubah angka numerik menjadi number', async () => {
    const db = dari([{ produk_id: 1, bahan_id: 2, judul: 'J', penulis: null, isbn: null,
      harga_beli: '40000.0000', harga_jual: '70000.00', stok: '3.000', aktif: true }]);
    expect(await daftarBuku(db as never)).toEqual([{ produk_id: 1, bahan_id: 2, judul: 'J', penulis: null,
      isbn: null, harga_beli: 40000, harga_jual: 70000, stok: 3, aktif: true }]);
  });
  it('menolak baris tanpa identitas', async () => {
    const db = dari([{ produk_id: null, bahan_id: 2, judul: 'J', penulis: null, isbn: null, harga_beli: 1, harga_jual: 1, stok: 0, aktif: true }]);
    await expect(daftarBuku(db as never)).rejects.toThrow('Data buku tidak lengkap');
  });
  it('melempar error database', async () => {
    await expect(daftarBuku(dari([], { message: 'gagal' }) as never)).rejects.toThrow('Gagal memuat buku');
  });
});
