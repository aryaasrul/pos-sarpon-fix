import { describe, expect, it, vi } from 'vitest';
import { catatStokAwalBean, catatStokAwalBuku, daftarBukuStokAwal } from './stok-awal';
import { buatWadahKas } from './kas';

const rpc = (hasil: { data?: unknown; error?: { code?: string; message: string } | null }) =>
  ({ rpc: vi.fn().mockResolvedValue({ data: hasil.data ?? null, error: hasil.error ?? null }) });

describe('catatStokAwalBean', () => {
  it('memetakan isian ke parameter RPC', async () => {
    const db = rpc({ data: 12 });
    const id = await catatStokAwalBean(db as never, {
      nama: 'Gayo', roaster: null, proses: 'natural', tglRoast: '2026-12-01', kelompok: null,
      gram: 250.5, hargaPerGram: 295
    });
    expect(id).toBe(12);
    expect(db.rpc).toHaveBeenCalledWith('catat_stok_awal_bean', {
      p_nama: 'Gayo', p_roaster: null, p_proses: 'natural', p_tgl_roast: '2026-12-01',
      p_kelompok: null, p_gram: 250.5, p_harga_per_gram: 295
    });
  });
  it('meneruskan pesan error', async () => {
    const db = rpc({ error: { code: 'P0021', message: 'Harga per gram harus lebih dari nol' } });
    await expect(catatStokAwalBean(db as never, {
      nama: 'G', roaster: null, proses: null, tglRoast: null, kelompok: null, gram: 1, hargaPerGram: 1
    })).rejects.toThrow('Harga per gram harus lebih dari nol');
  });
});

describe('catatStokAwalBuku', () => {
  it('mengirim baris sebagai p_baris dan mengembalikan jumlah buku', async () => {
    const db = rpc({ data: 2 });
    const baris = [{ bahan_id: 7, jumlah: 2 }, { bahan_id: 8, jumlah: 1 }];
    expect(await catatStokAwalBuku(db as never, baris)).toBe(2);
    expect(db.rpc).toHaveBeenCalledWith('catat_stok_awal_buku', { p_baris: baris });
  });
  it('meneruskan pesan buku yang sudah punya riwayat', async () => {
    const db = rpc({ error: { code: 'P0023', message: 'Buku "A" sudah punya riwayat stok, pakai opname' } });
    await expect(catatStokAwalBuku(db as never, [{ bahan_id: 7, jumlah: 1 }]))
      .rejects.toThrow('Buku "A" sudah punya riwayat stok, pakai opname');
  });
});

describe('daftarBukuStokAwal', () => {
  it('menandai buku yang sudah punya gerakan stok', async () => {
    const pilih = (data: unknown) => {
      const q: Record<string, unknown> = {};
      for (const m of ['select', 'eq', 'order', 'in', 'range']) q[m] = vi.fn(() => q);
      q.then = (ok: (v: unknown) => unknown) => Promise.resolve({ data, error: null }).then(ok);
      return q;
    };
    const buku = [
      { bahan_id: 7, judul: 'A', penulis: 'P', stok: 0 },
      { bahan_id: 8, judul: 'B', penulis: null, stok: 3 }
    ];
    const gerakan = [{ bahan_id: 8 }, { bahan_id: 8 }];
    const db = { from: vi.fn((t: string) => pilih(t === 'v_buku' ? buku : gerakan)) };
    expect(await daftarBukuStokAwal(db as never)).toEqual([
      { bahan_id: 7, judul: 'A', penulis: 'P', stok: 0, adaRiwayat: false },
      { bahan_id: 8, judul: 'B', penulis: null, stok: 3, adaRiwayat: true }
    ]);
  });
});

describe('daftarBukuStokAwal melewati batas 1000 baris PostgREST', () => {
  // Meniru max_rows = 1000: tiap permintaan hanya mendapat potongan .range(dari, sampai).
  const berhalaman = (semua: unknown[]) => {
    const q: Record<string, unknown> = {};
    let dari = 0, sampai = semua.length - 1;
    for (const m of ['select', 'eq', 'order', 'in']) q[m] = vi.fn(() => q);
    q.range = vi.fn((a: number, b: number) => { dari = a; sampai = b; return q; });
    q.then = (ok: (v: unknown) => unknown) =>
      Promise.resolve({ data: semua.slice(dari, Math.min(sampai, dari + 999) + 1), error: null }).then(ok);
    return q;
  };

  it('buku yang riwayatnya muncul setelah baris ke-1000 tetap terkunci', async () => {
    const buku = [{ bahan_id: 7, judul: 'A', penulis: null, stok: 0 }, { bahan_id: 8, judul: 'B', penulis: null, stok: 5 }];
    const gerakan = [...Array.from({ length: 1000 }, () => ({ bahan_id: 7 })), { bahan_id: 8 }];
    const db = { from: vi.fn((t: string) => berhalaman(t === 'v_buku' ? buku : gerakan)) };
    const hasil = await daftarBukuStokAwal(db as never);
    expect(hasil.find((b) => b.bahan_id === 8)?.adaRiwayat).toBe(true);
  });

  it('memuat lebih dari 1000 buku', async () => {
    const buku = Array.from({ length: 1001 }, (_, i) => ({ bahan_id: i + 1, judul: `J${i}`, penulis: null, stok: 0 }));
    const db = { from: vi.fn((t: string) => berhalaman(t === 'v_buku' ? buku : [])) };
    expect(await daftarBukuStokAwal(db as never)).toHaveLength(1001);
  });
});

describe('buatWadahKas', () => {
  it('memetakan isian ke parameter RPC', async () => {
    const db = rpc({ data: 3 });
    expect(await buatWadahKas(db as never, { nama: 'BCA', jenis: 'bank', saldoAwal: 500000 })).toBe(3);
    expect(db.rpc).toHaveBeenCalledWith('buat_wadah_kas', { p_nama: 'BCA', p_jenis: 'bank', p_saldo_awal: 500000 });
  });
  it('menerjemahkan nama ganda', async () => {
    const db = rpc({ error: { code: '23505', message: 'duplicate key value violates unique constraint "kas_wadah_nama_key"' } });
    await expect(buatWadahKas(db as never, { nama: 'BCA', jenis: 'bank', saldoAwal: 0 }))
      .rejects.toThrow('Nama wadah sudah dipakai');
  });
});
