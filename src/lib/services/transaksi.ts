import type { Db } from '$lib/server/supabase';
import { transaksiPastiDitolak } from '$lib/domain/pembayaran';

export class GagalTransaksi extends Error {
  constructor(message: string, public pastiDitolak: boolean) { super(message); }
}

export type ItemTransaksi = {
  produk_id: number; bahan_bean_id: number | null; qty: number;
};

export async function buatTransaksi(
  db: Db,
  items: ItemTransaksi[],
  wadahId: number,
  clientRequestId: string
): Promise<{ id: number; nomor: string }> {
  const { data, error } = await db.rpc('buat_transaksi', {
    p_items: items,
    p_wadah_id: wadahId,
    p_client_request_id: clientRequestId,
    p_catatan: null
  });
  if (error) throw new GagalTransaksi(`Gagal menyimpan transaksi: ${error.message}`, transaksiPastiDitolak(error));
  return data as { id: number; nomor: string };
}

export type RingkasTransaksi = {
  id: number; nomor: string; total: number; terjadi_pada: string;
  dibatalkan_pada: string | null; kas_wadah: { nama: string } | null;
};

export async function batalkanTransaksi(db: Db, transaksiId: number, alasan: string): Promise<void> {
  const { error } = await db.rpc('batalkan_transaksi', {
    p_transaksi_id: transaksiId, p_alasan: alasan
  });
  if (error) throw new Error(`Gagal membatalkan transaksi: ${error.message}`);
}

export async function riwayatTransaksi(db: Db, batas = 50): Promise<RingkasTransaksi[]> {
  const { data, error } = await db.from('transaksi')
    .select('id, nomor, total, terjadi_pada, dibatalkan_pada, kas_wadah(nama)')
    .order('terjadi_pada', { ascending: false })
    .limit(batas);
  if (error) throw new Error(`Gagal memuat riwayat: ${error.message}`);
  return data;
}
