import { describe, expect, it } from 'vitest';
import { bacaFormBuku, bacaFormPembelian } from './buku';

const form = (isi: Record<string, string>) => {
  const d = new FormData();
  for (const [k, v] of Object.entries(isi)) d.set(k, v);
  return d;
};
const baru = { judul: '  Atomic Habits ', penulis: ' James Clear ', isbn: ' 978 ', harga_beli: '60000', harga_jual: '95000' };

describe('bacaFormBuku', () => {
  it('merapikan input buku baru', () => {
    expect(bacaFormBuku(form(baru))).toEqual({ ok: true, nilai: {
      id: null, judul: 'Atomic Habits', penulis: 'James Clear', isbn: '978',
      hargaBeli: 60000, hargaJual: 95000, aktif: null } });
  });
  it('penulis dan ISBN kosong menjadi null', () => {
    const h = bacaFormBuku(form({ ...baru, penulis: ' ', isbn: '' }));
    expect(h).toMatchObject({ ok: true, nilai: { penulis: null, isbn: null } });
  });
  it.each([
    [{ judul: ' ' }, 'Judul'],
    [{ harga_jual: '' }, 'Harga jual'],
    [{ harga_jual: '-1' }, 'Harga jual'],
    [{ harga_jual: 'abc' }, 'Harga jual'],
    [{ harga_jual: '1e12' }, 'Harga jual'],
    [{ harga_beli: '' }, 'Harga beli'],
    [{ harga_beli: '-5' }, 'Harga beli']
  ])('menolak %j', (ubah, kata) => {
    const h = bacaFormBuku(form({ ...baru, ...ubah }));
    expect(h.ok).toBe(false);
    if (!h.ok) expect(h.pesan).toContain(kata);
  });
  it('harga beli boleh kosong saat mengubah buku yang ada', () => {
    const h = bacaFormBuku(form({ ...baru, id: '7', harga_beli: '' }));
    expect(h).toMatchObject({ ok: true, nilai: { id: 7, hargaBeli: null } });
  });
  it.each(['0', '-3', '1.5', 'x'])('menolak id buku %s', (id) => {
    expect(bacaFormBuku(form({ ...baru, id })).ok).toBe(false);
  });
  it('membaca pilihan aktif', () => {
    expect(bacaFormBuku(form({ ...baru, id: '7', aktif: 'tidak' }))).toMatchObject({ nilai: { aktif: false } });
    expect(bacaFormBuku(form({ ...baru, id: '7', aktif: 'ya' }))).toMatchObject({ nilai: { aktif: true } });
  });
});

const beli = { buku_id: '7', jumlah: '10', harga_total: '500000', wadah_id: '1', kunci: '81111111-1111-1111-1111-111111111111' };
describe('bacaFormPembelian', () => {
  it('membaca pembelian valid', () => {
    expect(bacaFormPembelian(form(beli))).toEqual({ ok: true, nilai: {
      bukuId: 7, jumlah: 10, hargaTotal: 500000, wadahId: 1, kunci: beli.kunci } });
  });
  it.each([
    [{ buku_id: '0' }, 'Buku'],
    [{ jumlah: '0' }, 'Jumlah'],
    [{ jumlah: '1.5' }, 'Jumlah'],
    [{ jumlah: '100001' }, 'Jumlah'],
    [{ harga_total: '0' }, 'Total harga'],
    [{ harga_total: 'abc' }, 'Total harga'],
    [{ wadah_id: '' }, 'Wadah'],
    [{ kunci: 'bukan-uuid' }, 'Kunci']
  ])('menolak %j', (ubah, kata) => {
    const h = bacaFormPembelian(form({ ...beli, ...ubah }));
    expect(h.ok).toBe(false);
    if (!h.ok) expect(h.pesan).toContain(kata);
  });
});
