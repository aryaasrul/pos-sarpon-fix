begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(10);

select has_table('public', 'produk', 'tabel produk ada');
select has_table('public', 'resep_versi', 'tabel resep_versi ada');
select has_table('public', 'resep_baris', 'tabel resep_baris ada');

-- harga_mode 'tetap' wajib punya harga_tetap
select throws_ok(
  $$ insert into public.produk (nama, kategori, harga_mode)
     values ('Buku A', 'buku', 'tetap') $$,
  '23514', null, 'harga_mode tetap tanpa harga_tetap ditolak'
);

insert into public.produk (id, nama, kategori) overriding system value
  values (800, 'V60', 'manual brew');
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (700, 800, 1, '2026-01-01');

-- slot bean wajib bahan_id null
select throws_ok(
  $$ insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
     values (700, 'bean', 1, 15) $$,
  '23514', null, 'baris peran=bean dengan bahan_id terisi ditolak'
);

-- baris tetap wajib bahan_id terisi
select throws_ok(
  $$ insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
     values (700, 'tetap', null, 1) $$,
  '23514', null, 'baris peran=tetap tanpa bahan_id ditolak'
);

-- hanya boleh satu slot bean per versi
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
  values (700, 'bean', null, 15);

select throws_ok(
  $$ insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
     values (700, 'bean', null, 18) $$,
  '23505', null, 'slot bean kedua ditolak'
);

-- resep_aktif memilih versi terakhir yang sudah berlaku
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (701, 800, 2, '2026-06-01');

select is( public.resep_aktif(800, '2026-03-01'), 700::bigint,
           'Maret memakai versi 1' );

-- Revisi di hari yang sama membuat versi baru; transaksi tetap merujuk versi lama.
select lives_ok(
  $$ insert into public.resep_versi (produk_id, versi, berlaku_dari)
     values (800, 3, '2026-06-01') $$,
  'versi resep baru pada tanggal sama diperbolehkan'
);
select is((select versi from public.resep_versi where id=public.resep_aktif(800,'2026-06-01')),3,'Tanggal sama memilih nomor versi terbaru');

select * from finish();
rollback;
