import { expectTypeOf, it } from 'vitest';
import type { Db, DbSchema } from './supabase';

it('mempertahankan kontrak RPC nullable yang diterima SQL', () => {
  expectTypeOf<{ p_produk_id: number; p_baris: []; p_catatan: null }>()
    .toExtend<DbSchema['public']['Functions']['simpan_resep_baru']['Args']>();
  expectTypeOf<{ p_nama: string; p_satuan: string; p_bahan_id: number; p_harga_total: null; p_jumlah_kemasan: null; p_berlaku_dari: string }>()
    .toExtend<DbSchema['public']['Functions']['simpan_bahan_non_bean']['Args']>();
});

it('menerima parameter nullable simpan_buku', () => {
  expectTypeOf<{ p_judul: string; p_penulis: null; p_isbn: null; p_harga_beli: null; p_harga_jual: number; p_buku_id: null; p_aktif: null }>()
    .toExtend<DbSchema['public']['Functions']['simpan_buku']['Args']>();
});

// Dikompilasi oleh npm run cek; tidak mengirim query saat test dijalankan.
function periksaKontrak(db: Db) {
  // @ts-expect-error nama tabel salah harus ditolak compiler
  db.from('produk_typo');
  // @ts-expect-error nama RPC salah harus ditolak compiler
  db.rpc('batalkan_transaksi_typo', {});
  // @ts-expect-error RPC membutuhkan ID number, bukan string
  db.rpc('batalkan_transaksi', { p_transaksi_id: '42', p_alasan: 'Salah input' });
  // @ts-expect-error kolom update tidak dikenal harus ditolak compiler
  db.from('produk').update({ harga_typo: 10000 });
  // @ts-expect-error id buku harus angka
  db.rpc('simpan_buku', { p_judul: 'J', p_penulis: null, p_isbn: null, p_harga_beli: null, p_harga_jual: 1, p_buku_id: 'x', p_aktif: null });
  // @ts-expect-error kunci idempotensi wajib dikirim
  db.rpc('catat_pembelian_buku', { p_buku_id: 1, p_jumlah: 1, p_harga_total: 1, p_wadah_id: 1 });
}
void periksaKontrak;
