import { describe, expect, it } from 'vitest';
import { bacaFormStokAwalBean, bacaFormStokAwalBuku, bacaFormWadah } from './stok-awal';

const form = (isi: Record<string, string>) => {
  const d = new FormData();
  for (const [k, v] of Object.entries(isi)) d.set(k, v);
  return d;
};

describe('bacaFormStokAwalBean', () => {
  const dasar = { nama: 'Gayo Wine', roaster: '', proses: 'natural', tgl_roast: '', varian_id: '3', gram: '250.5', harga_per_gram: '295' };

  it('menerima gram desimal dan mengosongkan isian opsional menjadi null', () => {
    expect(bacaFormStokAwalBean(form(dasar))).toEqual({ ok: true, nilai: {
      nama: 'Gayo Wine', roaster: null, proses: 'natural', tglRoast: null, varianId: 3,
      gram: 250.5, hargaPerGram: 295
    } });
  });
  it('menolak lot tanpa varian', () => {
    expect(bacaFormStokAwalBean(form({ ...dasar, varian_id: '' }))).toEqual({ ok: false, pesan: 'Pilih varian bean' });
  });
  it('menolak nama kosong', () => {
    expect(bacaFormStokAwalBean(form({ ...dasar, nama: ' ' }))).toEqual({ ok: false, pesan: 'Nama lot wajib diisi' });
  });
  it('menolak gram nol', () => {
    expect(bacaFormStokAwalBean(form({ ...dasar, gram: '0' }))).toEqual({ ok: false, pesan: 'Gram harus lebih dari nol' });
  });
  it('menolak harga per gram nol', () => {
    expect(bacaFormStokAwalBean(form({ ...dasar, harga_per_gram: '0' })))
      .toEqual({ ok: false, pesan: 'Harga per gram harus lebih dari nol' });
  });
  it('menolak tanggal roast yang bukan tanggal', () => {
    expect(bacaFormStokAwalBean(form({ ...dasar, tgl_roast: 'kemarin' })))
      .toEqual({ ok: false, pesan: 'Tanggal roast tidak valid' });
  });
});

describe('bacaFormStokAwalBuku', () => {
  it('mengambil isian jumlah_<id> yang > 0 dan melewati yang kosong atau 0', () => {
    expect(bacaFormStokAwalBuku(form({ jumlah_7: '2', jumlah_8: '', jumlah_9: '0', lain: '5' })))
      .toEqual({ ok: true, nilai: [{ bahan_id: 7, jumlah: 2 }] });
  });
  it('menolak jumlah pecahan, bukan membulatkan', () => {
    expect(bacaFormStokAwalBuku(form({ jumlah_7: '2.5' })))
      .toEqual({ ok: false, pesan: 'Jumlah harus bilangan bulat 0 atau lebih' });
  });
  it('menolak jumlah negatif', () => {
    expect(bacaFormStokAwalBuku(form({ jumlah_7: '-1' })))
      .toEqual({ ok: false, pesan: 'Jumlah harus bilangan bulat 0 atau lebih' });
  });
  it('menolak tabel yang kosong semua', () => {
    expect(bacaFormStokAwalBuku(form({ jumlah_7: '', jumlah_8: '0' })))
      .toEqual({ ok: false, pesan: 'Isi minimal satu jumlah' });
  });
});

describe('bacaFormWadah', () => {
  it('saldo kosong berarti 0', () => {
    expect(bacaFormWadah(form({ nama: ' Laci ', jenis: 'tunai', saldo_awal: '' })))
      .toEqual({ ok: true, nilai: { nama: 'Laci', jenis: 'tunai', saldoAwal: 0 } });
  });
  it('menolak jenis yang tidak dikenal', () => {
    expect(bacaFormWadah(form({ nama: 'X', jenis: 'dompet', saldo_awal: '0' })))
      .toEqual({ ok: false, pesan: 'Jenis wadah tidak dikenal' });
  });
  it('menolak saldo negatif', () => {
    expect(bacaFormWadah(form({ nama: 'X', jenis: 'bank', saldo_awal: '-1' })))
      .toEqual({ ok: false, pesan: 'Saldo awal harus angka 0 atau lebih' });
  });
  it('menolak nama kosong', () => {
    expect(bacaFormWadah(form({ nama: '', jenis: 'bank', saldo_awal: '0' })))
      .toEqual({ ok: false, pesan: 'Nama wadah wajib diisi' });
  });
});
