import { describe, expect, it, vi } from 'vitest';
import { actions } from '../../routes/(app)/riwayat/+page.server';

function event(isi: Record<string, string>, peran = 'owner', error: { message: string } | null = null) {
  return {
    request: new Request('http://localhost/riwayat', { method: 'POST', body: new URLSearchParams(isi) }),
    locals: { sesiAman: async () => ({ peran }), supabase: { rpc: vi.fn().mockResolvedValue({ data: null, error }) } }
  };
}
const valid = { transaksi_id: '42', alasan: '  Salah input pesanan  ', konfirmasi: 'ya' };
describe('pembatalan transaksi', () => {
  it('menolak kasir sebelum memanggil RPC', async () => {
    const e = event(valid, 'kasir');
    expect(await actions.batalkan(e as never)).toMatchObject({ status: 403 });
    expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
  });
  it.each([{ transaksi_id: '0' }, { transaksi_id: '1.5' }, { alasan: ' ' }, { konfirmasi: '' }])('memerlukan ID, alasan, dan konfirmasi valid', async (isi) => {
    const e = event({ ...valid, ...isi });
    expect(await actions.batalkan(e as never)).toMatchObject({ status: 400 });
    expect(e.locals.supabase.rpc).not.toHaveBeenCalled();
  });
  it('owner membatalkan lewat RPC dengan alasan yang dirapikan', async () => {
    const e = event(valid);
    expect(await actions.batalkan(e as never)).toMatchObject({ berhasil: true });
    expect(e.locals.supabase.rpc).toHaveBeenCalledWith('batalkan_transaksi', { p_transaksi_id: 42, p_alasan: 'Salah input pesanan' });
  });
  it('kegagalan RPC mempertahankan alasan untuk koreksi atau retry', async () => {
    const e = event(valid, 'owner', { message: 'Transaksi sudah dibatalkan' });
    expect(await actions.batalkan(e as never)).toMatchObject({ status: 400, data: { transaksiId: 42, alasan: 'Salah input pesanan', pesan: expect.stringContaining('sudah dibatalkan') } });
  });
});
