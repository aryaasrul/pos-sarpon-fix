import { describe, it, expect } from 'vitest';
import { tambah, ubahQty, totalKeranjang, kunciBaris, type BarisKeranjang } from './keranjang';

const v60Gayo: Omit<BarisKeranjang, 'qty'> = {
  produkId: 1, bahanBeanId: 10, nama: 'V60', beanNama: 'Gayo', harga: 6000
};
const v60Kenya: Omit<BarisKeranjang, 'qty'> = {
  produkId: 1, bahanBeanId: 11, nama: 'V60', beanNama: 'Kenya', harga: 7000
};

describe('keranjang', () => {
  it('menambahkan baris baru', () => {
    const isi = tambah([], v60Gayo);
    expect(isi).toHaveLength(1);
    expect(isi[0].qty).toBe(1);
  });

  it('menaikkan qty kalau produk dan bean sama', () => {
    const isi = tambah(tambah([], v60Gayo), v60Gayo);
    expect(isi).toHaveLength(1);
    expect(isi[0].qty).toBe(2);
  });

  it('memisahkan baris kalau beannya beda meski produknya sama', () => {
    const isi = tambah(tambah([], v60Gayo), v60Kenya);
    expect(isi).toHaveLength(2);
  });

  it('menghapus baris kalau qty jadi nol', () => {
    const isi = tambah([], v60Gayo);
    expect(ubahQty(isi, kunciBaris(isi[0]), 0)).toHaveLength(0);
  });

  it('menjumlahkan total dari harga × qty', () => {
    let isi = tambah([], v60Gayo);
    isi = ubahQty(isi, kunciBaris(isi[0]), 3);
    isi = tambah(isi, v60Kenya);
    expect(totalKeranjang(isi)).toBe(3 * 6000 + 7000);
  });
});
