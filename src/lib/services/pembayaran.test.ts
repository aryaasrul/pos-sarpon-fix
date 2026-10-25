import { describe, expect, it, vi } from 'vitest';
import { actions } from '../../routes/(app)/kasir/+page.server';

describe('hasil pembayaran kasir', () => {
  const isi = { items: '[{"produk_id":1,"bahan_bean_id":null,"qty":1}]', wadah_id: '1', kunci_idempotensi: 'dcae5d05-62bc-4150-b921-52bd0f39ee10' };
  function event(error: { code: string; message: string } | null) {
    return {
      request: new Request('http://localhost/kasir', { method: 'POST', body: new URLSearchParams(isi) }),
      locals: { supabase: { rpc: vi.fn().mockResolvedValue({ data: error ? null : { id: 1, nomor: 'TRX-1' }, error }) } }
    };
  }
  it('koneksi terputus tidak membuka pesanan untuk diedit', async () => {
    expect(await actions.simpan(event({ code: '', message: 'Failed to fetch' }) as never)).toMatchObject({ data: { pastiDitolak: false } });
  });
  it('penolakan SQL membuka koreksi pesanan', async () => {
    expect(await actions.simpan(event({ code: 'P0002', message: 'Stok tidak cukup' }) as never)).toMatchObject({ data: { pastiDitolak: true } });
  });
  it('retry sukses memakai kunci dan snapshot yang dikirim', async () => {
    const e = event(null);
    expect(await actions.simpan(e as never)).toMatchObject({ berhasil: true });
    expect(e.locals.supabase.rpc).toHaveBeenCalledWith('buat_transaksi', expect.objectContaining({ p_items: JSON.parse(isi.items), p_wadah_id: 1, p_client_request_id: isi.kunci_idempotensi }));
  });
});
