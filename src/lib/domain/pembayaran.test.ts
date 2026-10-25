import { describe, expect, it } from 'vitest';
import { siapkanPembayaran, transaksiPastiDitolak } from './pembayaran';

describe('retry pembayaran', () => {
  it('mempertahankan snapshot dan kunci ketika respons hilang lalu input berubah', () => {
    const pertama = siapkanPembayaran(null, 'pesanan-a', 1, 'kunci-a');
    const retry = siapkanPembayaran(pertama, 'pesanan-b', 2, 'kunci-b');
    expect(retry).toEqual({ items: 'pesanan-a', wadahId: 1, kunci: 'kunci-a' });
  });
  it('pesanan berikutnya memakai snapshot dan kunci baru setelah selesai', () => {
    expect(siapkanPembayaran(null, 'pesanan-b', 2, 'kunci-b')).toEqual({ items: 'pesanan-b', wadahId: 2, kunci: 'kunci-b' });
  });
  it('hanya penolakan SQL yang pasti boleh membuka koreksi pesanan', () => {
    expect(transaksiPastiDitolak({ code: '23514' })).toBe(true);
    expect(transaksiPastiDitolak({ code: 'P0002' })).toBe(true);
    expect(transaksiPastiDitolak({ code: '23505' })).toBe(false);
    expect(transaksiPastiDitolak({ code: '08006' })).toBe(false);
    expect(transaksiPastiDitolak({ code: '57014' })).toBe(false);
    expect(transaksiPastiDitolak({ code: '' })).toBe(false);
    expect(transaksiPastiDitolak({ code: 'PGRST000' })).toBe(false);
  });
});
