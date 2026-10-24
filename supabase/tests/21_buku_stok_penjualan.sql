begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(14);

select tes_buat_pengguna('71111111-1111-1111-1111-111111111111', 'owner', 'owner');
select tes_buat_pengguna('72222222-2222-2222-2222-222222222222', 'kasir', 'kasir');
insert into public.shift (dibuka_oleh) values ('71111111-1111-1111-1111-111111111111');
insert into public.kas_wadah (id, nama, jenis) overriding system value values (704, 'Laci', 'tunai');
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah) values (704, 'saldo_awal', 1000000);

select tes_jadi('71111111-1111-1111-1111-111111111111');
do $$ begin
  perform public.simpan_buku('Buku Stok', null, null, 40000, 70000);
  perform public.catat_pembelian_buku(
    (select bahan_id from public.v_buku where judul = 'Buku Stok'),
    2, 80000, 704, '91111111-1111-1111-1111-111111111111');
end $$;
reset role;

-- Kasir dapat membaca v_buku.
select tes_jadi('72222222-2222-2222-2222-222222222222');
select is((select count(*)::int from public.v_buku where judul = 'Buku Stok'), 1,
  'kasir dapat membaca v_buku');

-- Menjual seluruh stok (2) berhasil dan memotong tepat satu baris stok.
select lives_ok(
  $$ select public.buat_transaksi(
       jsonb_build_array(jsonb_build_object(
         'produk_id', (select produk_id from public.v_buku where judul = 'Buku Stok'),
         'bahan_bean_id', null, 'qty', 2)), 704) $$,
  'menjual buku sebanyak stok berhasil'
);
select is((select stok from public.v_buku where judul = 'Buku Stok'), 0::numeric, 'stok buku menjadi nol');
select is((select count(*)::int from public.stok_gerakan sg
           join public.bahan b on b.id = sg.bahan_id
           where b.nama = 'Buku Stok' and sg.jenis = 'jual'), 1,
  'tepat satu baris stok jual');

-- Stok nol: ditolak dengan P0019 dan pesan yang menyebut judul.
select throws_ok(
  $$ select public.buat_transaksi(
       jsonb_build_array(jsonb_build_object(
         'produk_id', (select produk_id from public.v_buku where judul = 'Buku Stok'),
         'bahan_bean_id', null, 'qty', 1)), 704) $$,
  'P0019', 'Stok buku Buku Stok tidak cukup', 'stok nol ditolak'
);
select is((select count(*)::int from public.transaksi_item ti
           join public.produk p on p.id = ti.produk_id where p.nama = 'Buku Stok'), 1,
  'penolakan tidak meninggalkan transaksi_item');
reset role;

-- Pembatalan mengembalikan stok buku.
select tes_jadi('71111111-1111-1111-1111-111111111111');
select lives_ok(
  $$ select public.batalkan_transaksi((select max(id) from public.transaksi), 'Uji') $$,
  'owner membatalkan penjualan buku'
);
select is((select stok from public.v_buku where judul = 'Buku Stok'), 2::numeric,
  'pembatalan mengembalikan stok buku');
reset role;

-- Pengecekan kumulatif dalam satu panggilan: 1 + 2 = 3 > stok 2.
select tes_jadi('72222222-2222-2222-2222-222222222222');
select throws_ok(
  $$ select public.buat_transaksi(
       jsonb_build_array(
         jsonb_build_object('produk_id', (select produk_id from public.v_buku where judul = 'Buku Stok'),
                            'bahan_bean_id', null, 'qty', 1),
         jsonb_build_object('produk_id', (select produk_id from public.v_buku where judul = 'Buku Stok'),
                            'bahan_bean_id', null, 'qty', 2)), 704) $$,
  'P0019', null, 'dua baris yang bersama melebihi stok ditolak'
);
-- 1 + 1 = 2 = stok: lolos.
select lives_ok(
  $$ select public.buat_transaksi(
       jsonb_build_array(
         jsonb_build_object('produk_id', (select produk_id from public.v_buku where judul = 'Buku Stok'),
                            'bahan_bean_id', null, 'qty', 1),
         jsonb_build_object('produk_id', (select produk_id from public.v_buku where judul = 'Buku Stok'),
                            'bahan_bean_id', null, 'qty', 1)), 704) $$,
  'dua baris yang bersama sama dengan stok lolos'
);
reset role;

-- Restok 5 lalu jual 6 ditolak, jual 5 lolos.
select tes_jadi('71111111-1111-1111-1111-111111111111');
select lives_ok(
  $$ select public.catat_pembelian_buku(
       (select bahan_id from public.v_buku where judul = 'Buku Stok'),
       5, 200000, 704, '91111111-1111-1111-1111-222222222222') $$,
  'owner restok 5'
);
reset role;
select tes_jadi('72222222-2222-2222-2222-222222222222');
select throws_ok(
  $$ select public.buat_transaksi(
       jsonb_build_array(jsonb_build_object(
         'produk_id', (select produk_id from public.v_buku where judul = 'Buku Stok'),
         'bahan_bean_id', null, 'qty', 6)), 704) $$,
  'P0019', null, 'menjual 6 dari stok 5 ditolak'
);
select lives_ok(
  $$ select public.buat_transaksi(
       jsonb_build_array(jsonb_build_object(
         'produk_id', (select produk_id from public.v_buku where judul = 'Buku Stok'),
         'bahan_bean_id', null, 'qty', 5)), 704) $$,
  'menjual 5 dari stok 5 berhasil'
);
reset role;

-- Regresi: barang yang TIDAK dilacak stoknya (mis. cup) tidak ikut dikunci/dicek
-- dan tetap bisa dijual tanpa menulis stok_gerakan.
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (9704, 'Cup Uji', 'barang', 'pcs', false);
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (9704, 1000.0000, current_date - 30);
insert into public.produk (id, nama, kategori, harga_mode, harga_tetap) overriding system value
  values (9704, 'Produk Cup Uji', 'lain', 'tetap', 5000);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (9704, 9704, 1, current_date);
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values (9704, 'tetap', 9704, 1);
select tes_jadi('72222222-2222-2222-2222-222222222222');
select lives_ok(
  $$ select public.buat_transaksi(
       jsonb_build_array(jsonb_build_object('produk_id', 9704, 'bahan_bean_id', null, 'qty', 1)), 704) $$,
  'barang tak dilacak stoknya tetap bisa dijual tanpa gerakan stok'
);
reset role;

select * from finish();
rollback;
