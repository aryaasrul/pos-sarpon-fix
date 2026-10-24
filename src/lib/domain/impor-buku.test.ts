import { describe, expect, it } from 'vitest';
import { parseCsv, siapkanBuku } from '../../../tools/impor-buku-lama.lib.mjs';

describe('parseCsv', () => {
  it('membaca header dan baris', () => {
    expect(parseCsv('a,b\n1,2\n3,4\n')).toEqual([{ a: '1', b: '2' }, { a: '3', b: '4' }]);
  });
  it('menangani kutip, koma, baris baru, dan kutip ganda dalam sel', () => {
    expect(parseCsv('t,d\n"Halo, dunia","baris1\nbaris2 ""kutip"""\n')).toEqual([
      { t: 'Halo, dunia', d: 'baris1\nbaris2 "kutip"' }]);
  });
  it('mengabaikan baris kosong dan CRLF', () => {
    expect(parseCsv('a\r\n1\r\n\r\n2\r\n')).toEqual([{ a: '1' }, { a: '2' }]);
  });
});

const lama = (o: Record<string, string>) => ({ title: 'J', author: '', isbn: '', purchase_price: '10', selling_price: '20', ...o });

describe('siapkanBuku', () => {
  it('memetakan kolom tabel books lama', () => {
    const h = siapkanBuku([lama({ title: ' Atomic Habits ', author: 'JC', isbn: '978', purchase_price: '60000', selling_price: '95000' })]);
    expect(h.buku).toEqual([{ judul: 'Atomic Habits', penulis: 'JC', isbn: '978', hargaBeli: 60000, hargaJual: 95000 }]);
    expect(h.peringatan).toEqual([]);
  });
  it('ISBN dan penulis kosong menjadi null', () => {
    expect(siapkanBuku([lama({})]).buku[0]).toMatchObject({ penulis: null, isbn: null });
  });
  it('melewati judul kosong dengan peringatan bernomor baris', () => {
    const h = siapkanBuku([lama({}), lama({ title: ' ' })]);
    expect(h.buku).toHaveLength(1);
    expect(h.peringatan.join('\n')).toContain('baris 3'); // header = baris 1, jadi data ke-2 = baris 3 di berkas
  });
  it('melewati ISBN ganda dalam file', () => {
    const h = siapkanBuku([lama({ isbn: '9' }), lama({ title: 'Lain', isbn: '9' })]);
    expect(h.buku).toHaveLength(1);
    expect(h.peringatan.join('\n')).toContain('ISBN ganda');
  });
  it('melewati judul ganda tanpa ISBN dalam file', () => {
    const h = siapkanBuku([lama({ title: 'Sama' }), lama({ title: 'Sama' })]);
    expect(h.buku).toHaveLength(1);
    expect(h.peringatan.join('\n')).toContain('judul ganda');
  });
  it('judul ganda tidak peka huruf besar-kecil dan spasi', () => {
    const h = siapkanBuku([lama({ title: 'Sama' }), lama({ title: '  sAMA ' })]);
    expect(h.buku).toHaveLength(1);
  });
  it('baris tanpa ISBN dengan judul yang sudah dipakai baris ber-ISBN dilewati', () => {
    const h = siapkanBuku([lama({ title: 'Sama', isbn: '1' }), lama({ title: 'Sama' })]);
    expect(h.buku).toHaveLength(1);
    expect(h.peringatan.join('\n')).toContain('judul ganda');
  });
  it('judul sama dengan ISBN berbeda dianggap buku berbeda (edisi)', () => {
    const h = siapkanBuku([lama({ title: 'Sama', isbn: '1' }), lama({ title: 'Sama', isbn: '2' })]);
    expect(h.buku).toHaveLength(2);
    expect(h.peringatan).toEqual([]);
  });
  it('melewati harga bukan angka atau negatif', () => {
    const h = siapkanBuku([lama({ selling_price: 'abc' }), lama({ title: 'B', purchase_price: '-1' })]);
    expect(h.buku).toHaveLength(0);
    expect(h.peringatan).toHaveLength(2);
  });
  it('memperingatkan harga beli nol tetapi tetap mengimpor', () => {
    const h = siapkanBuku([lama({ purchase_price: '0' })]);
    expect(h.buku).toHaveLength(1);
    expect(h.peringatan.join('\n')).toContain('HPP 0');
  });
});
