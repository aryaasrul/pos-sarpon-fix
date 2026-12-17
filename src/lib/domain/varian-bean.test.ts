import { describe, expect, it } from 'vitest';
import { bacaFormMenuBean, bacaFormUbahLot, bacaFormVarian, bacaVarianId } from './varian-bean';

const form = (isi: Record<string, string>) => {
  const d = new FormData();
  for (const [k, v] of Object.entries(isi)) d.set(k, v);
  return d;
};

describe('bacaFormVarian', () => {
  it('membaca varian baru', () => {
    expect(bacaFormVarian(form({ nama: '  Bajawa ', jenis: 'espresso', aktif: 'on' }))).toEqual({
      ok: true, nilai: { id: null, nama: 'Bajawa', jenis: 'espresso', aktif: true }
    });
  });
  it('membaca ubah varian; kotak aktif kosong berarti nonaktif', () => {
    expect(bacaFormVarian(form({ id: '7', nama: 'Kuro', jenis: 'filter' }))).toEqual({
      ok: true, nilai: { id: 7, nama: 'Kuro', jenis: 'filter', aktif: false }
    });
  });
  it('menolak nama kosong', () => {
    expect(bacaFormVarian(form({ nama: ' ', jenis: 'espresso' }))).toEqual({ ok: false, pesan: 'Nama varian wajib diisi' });
  });
  it('menolak jenis di luar espresso/filter/lainnya', () => {
    expect(bacaFormVarian(form({ nama: 'Musiman', jenis: 'seasonal' }))).toEqual({ ok: false, pesan: 'Pilih jenis varian' });
  });
});

describe('bacaFormMenuBean', () => {
  it('mengambil isian gram_<varian_id>; kosong dilewati', () => {
    expect(bacaFormMenuBean(form({ gram_3: '18', gram_4: '', gram_9: '14.5', lain: 'x' }))).toEqual({
      ok: true, nilai: [{ varian_id: 3, gram: 18 }, { varian_id: 9, gram: 14.5 }]
    });
  });
  it('semua kosong menghasilkan daftar kosong, bukan error', () => {
    expect(bacaFormMenuBean(form({ gram_3: '', gram_4: ' ' }))).toEqual({ ok: true, nilai: [] });
  });
  it('menolak gram nol atau bukan angka', () => {
    expect(bacaFormMenuBean(form({ gram_3: '0' }))).toEqual({ ok: false, pesan: 'Takaran harus lebih dari nol' });
    expect(bacaFormMenuBean(form({ gram_3: 'abc' }))).toEqual({ ok: false, pesan: 'Takaran harus lebih dari nol' });
  });
});

describe('bacaFormUbahLot', () => {
  const dasar = { id: '59', nama: ' Bajawa ', varian_id: '1', roaster: '', proses: 'natural', tgl_roast: '2026-12-01', harga_per_gram: '365', aktif: 'on' };
  it('membaca isian lot', () => {
    expect(bacaFormUbahLot(form(dasar))).toEqual({ ok: true, nilai: {
      id: 59, nama: 'Bajawa', varianId: 1, roaster: null, proses: 'natural', tglRoast: '2026-12-01', hargaPerGram: 365, aktif: true
    } });
  });
  it('menolak lot tanpa varian', () => {
    expect(bacaFormUbahLot(form({ ...dasar, varian_id: '' }))).toEqual({ ok: false, pesan: 'Pilih varian bean' });
  });
  it('menolak harga nol', () => {
    expect(bacaFormUbahLot(form({ ...dasar, harga_per_gram: '0' }))).toEqual({ ok: false, pesan: 'Harga per gram harus lebih dari nol' });
  });
  it('menolak nama kosong', () => {
    expect(bacaFormUbahLot(form({ ...dasar, nama: '' }))).toEqual({ ok: false, pesan: 'Nama lot wajib diisi' });
  });
});

describe('bacaVarianId', () => {
  it('bilangan bulat positif atau null', () => {
    expect(bacaVarianId(form({ varian_id: '4' }))).toBe(4);
    expect(bacaVarianId(form({ varian_id: '' }))).toBeNull();
    expect(bacaVarianId(form({}))).toBeNull();
    expect(bacaVarianId(form({ varian_id: '1.5' }))).toBeNull();
  });
});
