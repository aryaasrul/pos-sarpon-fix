import { describe, expect, it, vi } from 'vitest';
import { daftarProduk } from './produk';

// Query builder tiruan yang mencatat setiap pemanggilan berantai.
function dbTiruan(data: unknown[]) {
  const panggilan: [string, unknown[]][] = [];
  const builder: Record<string, unknown> = {};
  for (const m of ['select', 'neq', 'order']) {
    builder[m] = vi.fn((...args: unknown[]) => { panggilan.push([m, args]); return builder; });
  }
  builder.then = (selesai: (v: unknown) => unknown) => selesai({ data, error: null });
  return { db: { from: vi.fn(() => builder) }, panggilan };
}

describe('daftarProduk', () => {
  it('tidak memuat buku: buku punya tab Katalog sendiri', async () => {
    const { db, panggilan } = dbTiruan([]);
    await daftarProduk(db as never);
    expect(db.from).toHaveBeenCalledWith('produk');
    expect(panggilan).toContainEqual(['neq', ['kategori', 'buku']]);
  });
});
