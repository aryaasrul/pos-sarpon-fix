import { describe, expect, it, vi } from 'vitest';
import { actions as aksiDaftar, load as muatDaftar } from '../../routes/(app)/katalog/buku/+page.server';
import { actions as aksiForm } from '../../routes/(app)/katalog/buku/form/+page.server';
import { actions as aksiBeli } from '../../routes/(app)/katalog/buku/beli/+page.server';

const bukuView = [{ produk_id: 1, bahan_id: 7, judul: 'Atomic Habits', penulis: 'JC', isbn: '9',
  harga_beli: 60000, harga_jual: 95000, stok: 3, aktif: true }];

function event(isi: Record<string, string>, peran = 'owner', error: { code?: string; message: string } | null = null) {
  return {
    request: new Request('http://localhost/x', { method: 'POST', body: new URLSearchParams(isi) }),
    locals: {
      sesiAman: async () => ({ peran }),
      supabase: {
        rpc: vi.fn().mockResolvedValue({ data: 1, error }),
        from: vi.fn().mockReturnValue({ select: () => ({ order: async () => ({ data: bukuView, error: null }) }) })
      }
    }
  };
}
const formBaru = { judul: 'Buku', harga_beli: '10', harga_jual: '20' };
const beli = { buku_id: '7', jumlah: '2', harga_total: '100', wadah_id: '1', kunci: '81111111-1111-1111-1111-111111111111' };

describe('form buku', () => {
  it('menolak kasir sebelum RPC', async () => {
    const e = event(formBaru, 'kasir');
    expect(await aksiForm.default(e as never)).toMatchObject({ status: 403 });
    expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
  });
  it('input tidak valid dijawab 400 dan RPC tidak dipanggil', async () => {
    const e = event({ ...formBaru, harga_jual: '' });
    expect(await aksiForm.default(e as never)).toMatchObject({ status: 400 });
    expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
  });
  it('sukses mengalihkan ke daftar', async () => {
    const e = event(formBaru);
    await expect(aksiForm.default(e as never)).rejects.toMatchObject({ status: 303, location: '/katalog/buku?tersimpan=1' });
    expect(e.locals.supabase.rpc).toHaveBeenCalledWith('simpan_buku', expect.objectContaining({ p_judul: 'Buku', p_buku_id: null }));
  });
  it('kegagalan RPC mempertahankan isian', async () => {
    const e = event(formBaru, 'owner', { code: '23505', message: 'duplicate key ... bahan_isbn_unik' });
    expect(await aksiForm.default(e as never)).toMatchObject({ status: 400, data: { pesan: 'ISBN sudah dipakai buku lain', nilai: { judul: 'Buku' } } });
  });
});

describe('beli buku', () => {
  it('menolak kasir', async () => {
    const e = event(beli, 'kasir');
    expect(await aksiBeli.default(e as never)).toMatchObject({ status: 403 });
    expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
  });
  it('sukses memanggil RPC dengan kunci dari form', async () => {
    const e = event(beli);
    await expect(aksiBeli.default(e as never)).rejects.toMatchObject({ status: 303 });
    expect(e.locals.supabase.rpc).toHaveBeenCalledWith('catat_pembelian_buku',
      expect.objectContaining({ p_buku_id: 7, p_client_request_id: beli.kunci }));
  });
  it('gagal mempertahankan kunci yang sama untuk retry', async () => {
    const e = event(beli, 'owner', { code: 'P0004', message: 'Jumlah harus lebih dari nol' });
    expect(await aksiBeli.default(e as never)).toMatchObject({ status: 400, data: { kunci: beli.kunci } });
  });
});

describe('ubahAktif', () => {
  it('menolak kasir', async () => {
    const e = event({ buku_id: '7', aktif: 'tidak' }, 'kasir');
    expect(await aksiDaftar.ubahAktif(e as never)).toMatchObject({ status: 403 });
  });
  it('menonaktifkan dengan mempertahankan data buku', async () => {
    const e = event({ buku_id: '7', aktif: 'tidak' });
    expect(await aksiDaftar.ubahAktif(e as never)).toMatchObject({ berhasil: true });
    expect(e.locals.supabase.rpc).toHaveBeenCalledWith('simpan_buku', {
      p_judul: 'Atomic Habits', p_penulis: 'JC', p_isbn: '9', p_harga_beli: null,
      p_harga_jual: 95000, p_buku_id: 7, p_aktif: false
    });
  });
  it('buku yang tidak ada dijawab 404', async () => {
    expect(await aksiDaftar.ubahAktif(event({ buku_id: '99', aktif: 'ya' }) as never)).toMatchObject({ status: 404 });
  });
});

describe('daftar buku (load)', () => {
  const semuaBuku = [
    { ...bukuView[0] },
    { ...bukuView[0], produk_id: 2, bahan_id: 8, judul: 'Nonaktif', harga_beli: 40000, aktif: false }
  ];
  function eventLoad(peran: string) {
    return {
      url: new URL('http://localhost/katalog/buku'),
      locals: {
        sesiAman: async () => ({ peran }),
        supabase: { from: vi.fn().mockReturnValue({ select: () => ({ order: async () => ({ data: semuaBuku, error: null }) }) }) }
      }
    };
  }
  it('kasir: harga beli dikosongkan dan buku nonaktif tidak ikut', async () => {
    const hasil = (await muatDaftar(eventLoad('kasir') as never)) as { buku: { harga_beli: number | null; aktif: boolean }[] };
    expect(hasil.buku).toHaveLength(1);
    expect(hasil.buku.every((b) => b.harga_beli === null && b.aktif)).toBe(true);
  });
  it('owner: harga beli dipertahankan dan semua buku tampil', async () => {
    const hasil = (await muatDaftar(eventLoad('owner') as never)) as { buku: { harga_beli: number | null }[] };
    expect(hasil.buku.map((b) => b.harga_beli)).toEqual([60000, 40000]);
  });
});
