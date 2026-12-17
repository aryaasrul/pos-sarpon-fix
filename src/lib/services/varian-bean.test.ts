import { describe, expect, it, vi } from 'vitest';
import { ambilLot, aturMenuBean, daftarMenuBean, daftarVarian, simpanVarian, ubahLot } from './varian-bean';
import { catatPembelianBean } from './bahan';

const rpc = (hasil: { data?: unknown; error?: { code?: string; message: string } | null }) =>
  ({ rpc: vi.fn().mockResolvedValue({ data: hasil.data ?? null, error: hasil.error ?? null }) });

/** Rantai query PostgREST tiruan: setiap metode mengembalikan dirinya, await menghasilkan `hasil`. */
const tabel = (hasil: { data: unknown; error?: { message: string } | null }) => {
  const rantai: Record<string, unknown> = {};
  for (const m of ['select', 'eq', 'order', 'maybeSingle', 'lte', 'limit']) rantai[m] = vi.fn(() => rantai);
  rantai.then = (selesai: (v: unknown) => unknown) => Promise.resolve({ data: hasil.data, error: hasil.error ?? null }).then(selesai);
  return rantai;
};

describe('simpanVarian', () => {
  it('memetakan isian ke parameter RPC', async () => {
    const db = rpc({ data: 3 });
    expect(await simpanVarian(db as never, { id: null, nama: 'Bajawa', jenis: 'espresso', aktif: true })).toBe(3);
    expect(db.rpc).toHaveBeenCalledWith('simpan_varian_bean', { p_id: null, p_nama: 'Bajawa', p_jenis: 'espresso', p_aktif: true });
  });
  it('menerjemahkan nama ganda', async () => {
    const db = rpc({ error: { code: '23505', message: 'duplicate key value violates unique constraint' } });
    await expect(simpanVarian(db as never, { id: null, nama: 'bajawa', jenis: 'espresso', aktif: true }))
      .rejects.toThrow('Nama varian sudah dipakai');
  });
});

describe('aturMenuBean', () => {
  it('mengirim daftar sebagai p_baris', async () => {
    const db = rpc({ data: 1 });
    expect(await aturMenuBean(db as never, 5, [{ varian_id: 3, gram: 18 }])).toBe(1);
    expect(db.rpc).toHaveBeenCalledWith('atur_menu_bean', { p_produk_id: 5, p_baris: [{ varian_id: 3, gram: 18 }] });
  });
  it('meneruskan pesan error', async () => {
    const db = rpc({ error: { code: 'P0027', message: 'Varian bean tidak ditemukan atau sudah nonaktif' } });
    await expect(aturMenuBean(db as never, 5, [{ varian_id: 3, gram: 18 }])).rejects.toThrow('sudah nonaktif');
  });
});

describe('ubahLot', () => {
  it('memetakan isian ke parameter RPC', async () => {
    const db = rpc({ data: null });
    await ubahLot(db as never, { id: 59, nama: 'Bajawa', varianId: 1, roaster: null, proses: 'natural', tglRoast: null, hargaPerGram: 365, aktif: true });
    expect(db.rpc).toHaveBeenCalledWith('ubah_lot_bean', {
      p_lot_id: 59, p_nama: 'Bajawa', p_varian_id: 1, p_roaster: null, p_proses: 'natural', p_tgl_roast: null, p_harga_per_gram: 365, p_aktif: true
    });
  });
});

describe('catatPembelianBean', () => {
  it('mengirim varian sebagai p_varian_id', async () => {
    const db = rpc({ data: 60 });
    await catatPembelianBean(db as never, { nama: 'Bajawa', roaster: null, proses: null, tglRoast: null, gram: 1000, hargaTotal: 365000, wadahId: 4, varianId: 1 });
    expect(db.rpc).toHaveBeenCalledWith('catat_pembelian_bean', {
      p_nama: 'Bajawa', p_roaster: null, p_proses: null, p_tgl_roast: null, p_gram: 1000, p_harga_total: 365000, p_wadah_id: 4, p_varian_id: 1
    });
  });
});

describe('daftarVarian', () => {
  it('menyaring aktif saja bila diminta', async () => {
    const q = tabel({ data: [{ id: 1, nama: 'Bajawa', jenis: 'espresso', aktif: true }] });
    const db = { from: vi.fn(() => q) };
    expect(await daftarVarian(db as never, { aktifSaja: true })).toEqual([{ id: 1, nama: 'Bajawa', jenis: 'espresso', aktif: true }]);
    expect(db.from).toHaveBeenCalledWith('bean_varian');
    expect(q.eq).toHaveBeenCalledWith('aktif', true);
  });
});

describe('daftarMenuBean', () => {
  it('meratakan nama dan jenis varian', async () => {
    const q = tabel({ data: [{ varian_id: 1, gram: '18.000', bean_varian: { nama: 'Bajawa', jenis: 'espresso', aktif: false } }] });
    const db = { from: vi.fn(() => q) };
    expect(await daftarMenuBean(db as never, 5)).toEqual([{ varian_id: 1, nama: 'Bajawa', jenis: 'espresso', aktif: false, gram: 18 }]);
    expect(q.eq).toHaveBeenCalledWith('produk_id', 5);
  });
});

describe('ambilLot', () => {
  it('null bila lot tidak ada', async () => {
    const db = { from: vi.fn(() => tabel({ data: null })) };
    expect(await ambilLot(db as never, 999)).toBeNull();
  });
});

describe('daftarLotBean setelah harga lot diubah', () => {
  it('memakai harga berlaku terbaru, bukan baris harga yang kebetulan datang terakhir', async () => {
    const { daftarLotBean } = await import('./bahan');
    const kueri: Record<string, ReturnType<typeof tabel>> = {
      bahan: tabel({ data: [{ id: 1, nama: 'Bajawa', jenis: 'bean', satuan: 'gram', lacak_stok: true, aktif: true, kelompok: null, roaster: null, proses: null, varian_id: 1, bean_varian: { nama: 'Bajawa', jenis: 'espresso' } }] }),
      v_stok_bahan: tabel({ data: [{ id: 1, stok: 500 }] }),
      // Urutan seperti yang dikembalikan basis data untuk order berlaku_dari desc.
      bahan_harga: tabel({ data: [{ bahan_id: 1, harga_satuan: 400, berlaku_dari: '2026-12-17' }, { bahan_id: 1, harga_satuan: 350, berlaku_dari: '2026-12-07' }] })
    };
    const db = { from: vi.fn((t: string) => kueri[t]) };
    const [lot] = await daftarLotBean(db as never);
    expect(lot.harga_satuan).toBe(400);
    expect(kueri.bahan_harga.order).toHaveBeenCalledWith('berlaku_dari', { ascending: false });
  });
});

describe('daftarVarian tanpa pengelompokan jenis', () => {
  it('mengurutkan varian hanya menurut nama', async () => {
    const { daftarVarian } = await import('./varian-bean');
    const t = tabel({ data: [] });
    await daftarVarian({ from: vi.fn(() => t) } as never);
    expect(t.order).toHaveBeenCalledTimes(1);
    expect(t.order).toHaveBeenCalledWith('nama');
  });
});
