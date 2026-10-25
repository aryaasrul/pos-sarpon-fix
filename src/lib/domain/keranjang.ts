export type BarisKeranjang = {
  produkId: number;
  bahanBeanId: number | null;
  nama: string;
  beanNama: string | null;
  harga: number;
  qty: number;
};

/** Produk yang sama dengan bean berbeda adalah baris berbeda:
 *  harganya memang berbeda karena HPP-nya ikut lot. */
export function kunciBaris(b: Pick<BarisKeranjang, 'produkId' | 'bahanBeanId'>): string {
  return `${b.produkId}:${b.bahanBeanId ?? '-'}`;
}

export function tambah(
  isi: BarisKeranjang[],
  baris: Omit<BarisKeranjang, 'qty'>
): BarisKeranjang[] {
  const kunci = kunciBaris(baris);
  const ada = isi.find((b) => kunciBaris(b) === kunci);
  if (ada) {
    return isi.map((b) => (kunciBaris(b) === kunci ? { ...b, qty: b.qty + 1 } : b));
  }
  return [...isi, { ...baris, qty: 1 }];
}

export function ubahQty(
  isi: BarisKeranjang[],
  kunci: string,
  qty: number
): BarisKeranjang[] {
  if (qty <= 0) return isi.filter((b) => kunciBaris(b) !== kunci);
  return isi.map((b) => (kunciBaris(b) === kunci ? { ...b, qty } : b));
}

export function totalKeranjang(isi: BarisKeranjang[]): number {
  return isi.reduce((jml, b) => jml + b.harga * b.qty, 0);
}

/** Buku punya stok terbatas; menu lain memakai null (tanpa batas).
 *  Ini hanya kenyamanan layar: penjaga sebenarnya ada di buat_transaksi. */
export function bolehTambah(qtyDiKeranjang: number, stok: number | null): boolean {
  return stok === null || qtyDiKeranjang < stok;
}
