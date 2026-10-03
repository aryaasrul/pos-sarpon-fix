import { describe, it, expect, vi } from 'vitest';
import { actions as bahan } from '../../routes/(app)/katalog/bahan/non-bean/+page.server';
import { actions as resep } from '../../routes/(app)/katalog/produk/[id]/resep/+page.server';

function event(isi: Record<string, string>, peran = 'owner') {
  const rpc = vi.fn().mockResolvedValue({ data: 42, error: null });
  return {
    params: { id: '7' },
    request: new Request('http://localhost/uji', { method: 'POST', body: new URLSearchParams(isi) }),
    locals: { sesiAman: async () => ({ peran }), supabase: { rpc } }
  };
}

describe('Alur form bahan dan resep', () => {
  const valid = { nama: 'Susu', satuan: 'ml', jumlah_kemasan: '1000', harga_total: '20000', berlaku_dari: '2026-10-03' };
  it('ukuran nol menolak penyimpanan dan mempertahankan isian koreksi', async () => {
    const e = event({ ...valid, jumlah_kemasan: '0' });
    const hasil = await bahan.default(e as never);
    expect(hasil).toMatchObject({ status: 400, data: { nilai: { nama: 'Susu', harga_total: '20000' } } });
    expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
  });
  it('tanggal kalender yang tidak ada tidak disimpan', async () => {
    const e = event({ ...valid, berlaku_dari: '2026-02-30' });
    expect(await bahan.default(e as never)).toMatchObject({ status: 400 });
    expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
  });
  it('menyimpan ukuran dan harga kemasan ke SQL, tanpa menghitung HPP di frontend', async () => {
    const e = event(valid);
    await expect(bahan.default(e as never)).rejects.toMatchObject({ status: 303, location: '/katalog/bahan/non-bean?tersimpan=1' });
    expect(e.locals.supabase.rpc).toHaveBeenCalledWith('simpan_bahan_non_bean', expect.objectContaining({ p_jumlah_kemasan: 1000, p_harga_total: 20000, p_bahan_id: null }));
  });
  it('pengubahan nama tidak membuat harga nol ketika harga dikosongkan', async () => {
    const e = event({ ...valid, id: '42', harga_total: '', jumlah_kemasan: '' });
    await expect(bahan.default(e as never)).rejects.toMatchObject({ status: 303 });
    expect(e.locals.supabase.rpc).toHaveBeenCalledWith('simpan_bahan_non_bean', expect.objectContaining({ p_bahan_id: 42, p_harga_total: null }));
  });
  it('kasir tidak dapat mengirim form kelola bahan secara langsung', async () => {
    const e = event(valid, 'kasir');
    expect(await bahan.default(e as never)).toMatchObject({ status: 403 });
    expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
  });
  it('resep berbentuk objek atau takaran null ditolak sebelum RPC', async () => {
    for (const baris of ['{}', '[{"peran":"bean","jumlah":null}]']) {
      const e = event({ baris });
      expect(await resep.simpan(e as never)).toMatchObject({ status: 400 });
      expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
    }
  });
});
