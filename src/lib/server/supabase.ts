import type { SupabaseClient } from '@supabase/supabase-js';
import type { Database } from '$lib/types/db';

/** Semua service menerima client dari locals, tidak membuat sendiri,
 *  supaya sesi user selalu ikut dan RLS tetap berlaku. */
type Functions = Database['public']['Functions'];
type NullableArgs<F extends keyof Functions, K extends keyof Functions[F]['Args']> =
  Omit<Functions[F], 'Args'> & {
    Args: Omit<Functions[F]['Args'], K> & {
      [P in K]: Functions[F]['Args'][P] | null
    }
  };

/** Generator tidak mengetahui nullability parameter SQL. Hanya parameter
 * yang memang menerima NULL menurut migration yang diperluas di sini. */
export type DbSchema = Omit<Database, 'public'> & {
  public: Omit<Database['public'], 'Functions'> & {
    Functions: Omit<Functions, 'catat_pembelian_bean' | 'simpan_bahan_non_bean' | 'simpan_resep_baru' | 'buat_transaksi' | 'catat_kas' | 'transfer_kas' | 'tutup_kasir_harian' | 'catat_opname' | 'catat_keluar_stok' | 'simpan_buku' | 'catat_stok_awal_bean' | 'simpan_varian_bean' | 'ubah_lot_bean'> & {
      catat_pembelian_bean: NullableArgs<'catat_pembelian_bean', 'p_roaster' | 'p_proses' | 'p_tgl_roast'>;
      simpan_bahan_non_bean: NullableArgs<'simpan_bahan_non_bean', 'p_bahan_id' | 'p_harga_total' | 'p_jumlah_kemasan'>;
      simpan_resep_baru: NullableArgs<'simpan_resep_baru', 'p_catatan'>;
      buat_transaksi: NullableArgs<'buat_transaksi', 'p_catatan'>;
      catat_kas: NullableArgs<'catat_kas', 'p_catatan'>;
      transfer_kas: NullableArgs<'transfer_kas', 'p_catatan'>;
      tutup_kasir_harian: NullableArgs<'tutup_kasir_harian', 'p_catatan'>;
      catat_opname: NullableArgs<'catat_opname', 'p_catatan'>;
      catat_keluar_stok: NullableArgs<'catat_keluar_stok', 'p_catatan'>;
      simpan_buku: NullableArgs<'simpan_buku', 'p_penulis' | 'p_isbn' | 'p_harga_beli' | 'p_buku_id' | 'p_aktif'>;
      catat_stok_awal_bean: NullableArgs<'catat_stok_awal_bean', 'p_roaster' | 'p_proses' | 'p_tgl_roast'>;
      simpan_varian_bean: NullableArgs<'simpan_varian_bean', 'p_id'>;
      ubah_lot_bean: NullableArgs<'ubah_lot_bean', 'p_roaster' | 'p_proses' | 'p_tgl_roast'>;
    }
  }
};
export type Db = SupabaseClient<DbSchema>;
