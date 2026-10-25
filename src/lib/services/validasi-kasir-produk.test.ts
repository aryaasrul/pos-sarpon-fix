import { describe, expect, it, vi } from 'vitest';
import { actions as kasir } from '../../routes/(app)/kasir/+page.server';
import { actions as produk } from '../../routes/(app)/katalog/produk/+page.server';

function event(isi: Record<string, string>) {
  const upsert = vi.fn().mockReturnValue({ select: () => ({ single: async () => ({ data: { id: 1 }, error: null }) }) });
  const rpc = vi.fn().mockResolvedValue({ data: { nomor: 'TRX-1' }, error: null });
  return { request: new Request('http://localhost/uji', { method: 'POST', body: new URLSearchParams(isi) }), locals: { supabase: { rpc, from: () => ({ upsert }) } }, upsert };
}
const pembayaran = { items: '[{"produk_id":1,"bahan_bean_id":null,"qty":1}]', wadah_id: '1', kunci_idempotensi: 'dcae5d05-62bc-4150-b921-52bd0f39ee10' };
const menu = { nama: 'Kopi', kategori: 'Kopi', harga_mode: 'turunan', margin: '30', pembulatan: '1000', biaya_lain: '0' };

describe('validasi kasir', () => {
  it.each(['null', '{}', '[]', '[null]', '[{"produk_id":1,"qty":0,"bahan_bean_id":null}]', '[{"produk_id":1,"qty":1.5,"bahan_bean_id":null}]', '[{"produk_id":0,"qty":1,"bahan_bean_id":null}]', '[{"produk_id":1,"qty":1,"bahan_bean_id":-1}]', '[{"produk_id":1,"qty":2147483648,"bahan_bean_id":null}]'])('menolak keranjang %s sebelum RPC', async (items) => {
    const e = event({ ...pembayaran, items });
    expect(await kasir.simpan(e as never)).toMatchObject({ status: 400, data: { pastiDitolak: true } });
    expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
  });
  it.each([{ wadah_id: '-1' }, { wadah_id: '1.5' }, { kunci_idempotensi: 'bukan-uuid' }])('menolak pembayaran tidak valid', async (isi) => {
    const e = event({ ...pembayaran, ...isi });
    expect(await kasir.simpan(e as never)).toMatchObject({ status: 400, data: { pastiDitolak: true } });
    expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
  });
});
describe('margin produk dalam persen', () => {
  it('menyimpan 30 persen sebagai pecahan 0.3', async () => {
    const e = event(menu);
    expect(await produk.simpan(e as never)).toMatchObject({ berhasil: true });
    expect(e.upsert).toHaveBeenCalledWith(expect.objectContaining({ margin: 0.3 }));
  });
  it.each<Record<string, string>>([{ margin: '' }, { margin: 'NaN' }, { margin: '-1' }, { margin: '1000' }, { pembulatan: '0' }, { biaya_lain: '-1' }, { harga_mode: 'asal' }, { nama: ' ' }, { kategori: '' }, { harga_mode: 'tetap', harga_tetap: 'NaN' }])('menolak pengaturan harga tidak valid', async (isi) => {
    const e = event({ ...menu, ...isi });
    expect(await produk.simpan(e as never)).toMatchObject({ status: 400 });
    expect(e.upsert).not.toHaveBeenCalled();
  });
  it('mode harga tetap memakai default untuk field turunan yang tidak ditampilkan', async () => {
    const e = event({ nama: 'Buku', kategori: 'Buku', harga_mode: 'tetap', harga_tetap: '50000' });
    expect(await produk.simpan(e as never)).toMatchObject({ berhasil: true });
    expect(e.upsert).toHaveBeenCalledWith(expect.objectContaining({ harga_tetap: 50000, margin: 0.3, pembulatan: 1000, biaya_lain: 0 }));
  });
});
