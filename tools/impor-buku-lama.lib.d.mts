export type BukuImpor = { judul: string; penulis: string | null; isbn: string | null; hargaBeli: number; hargaJual: number };
export function parseCsv(teks: string): Record<string, string>[];
export function siapkanBuku(baris: Record<string, string>[]): { buku: BukuImpor[]; peringatan: string[] };
