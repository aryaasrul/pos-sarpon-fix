export type Pembayaran = { items: string; wadahId: number; kunci: string };

/** Retry mengirim snapshot pertama, bukan input yang berubah. */
export function siapkanPembayaran(pending: Pembayaran | null, items: string, wadahId: number, kunci: string): Pembayaran {
  return pending ?? { items, wadahId, kunci };
}

/** Konflik unique, timeout, dan koneksi putus bukan bukti transaksi ditolak. */
export function transaksiPastiDitolak(error: { code?: string }): boolean {
  const code = error.code ?? '';
  return code !== '23505' && /^(22|23|P0)[A-Z0-9]{3}$/.test(code);
}
