import { describe, it, expect } from 'vitest';
import { rupiah, gram, tanggalSingkat } from './format';

describe('rupiah', () => {
  it('memformat dengan pemisah ribuan dan tanpa desimal', () => {
    expect(rupiah(6000)).toBe('Rp 6.000');
    expect(rupiah(1234567)).toBe('Rp 1.234.567');
  });
  it('menangani nol dan negatif', () => {
    expect(rupiah(0)).toBe('Rp 0');
    expect(rupiah(-5000)).toBe('−Rp 5.000');
  });
});

describe('gram', () => {
  it('memakai kg di atas seribu', () => {
    expect(gram(934)).toBe('934 g');
    expect(gram(1000)).toBe('1 kg');
    expect(gram(1250)).toBe('1,25 kg');
  });
  it('menampilkan stok minus apa adanya', () => {
    expect(gram(-72)).toBe('−72 g');
  });
});

describe('tanggalSingkat', () => {
  it('memformat sebagai tanggal Indonesia', () => {
    expect(tanggalSingkat('2026-09-08T03:00:00Z')).toBe('8 Sep 2026');
  });
});
