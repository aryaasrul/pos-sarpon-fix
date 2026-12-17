begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(9);

select has_table('public', 'bahan', 'tabel bahan ada');
select has_table('public', 'bahan_harga', 'tabel bahan_harga ada');

-- bean wajib bersatuan gram dan dilacak stoknya
select throws_ok(
  $$ insert into public.bahan (nama, jenis, satuan, lacak_stok)
     values ('Gayo', 'bean', 'ml', true) $$,
  '23514', null, 'bean bersatuan selain gram ditolak'
);

select throws_ok(
  $$ insert into public.bahan (nama, jenis, satuan, lacak_stok)
     values ('Gayo', 'bean', 'gram', false) $$,
  '23514', null, 'bean tanpa lacak_stok ditolak'
);

select lives_ok(
  $$ insert into public.bahan (nama, jenis, satuan, lacak_stok, kelompok, varian_id)
     values ('Gayo Lot Juni', 'bean', 'gram', true, 'Gayo', tes_varian()) $$,
  'lot bean valid diterima'
);

-- harga per tanggal: ambil yang berlaku terakhir sebelum/pada tanggal
insert into public.bahan (id, nama, jenis, satuan, lacak_stok)
  overriding system value values (900, 'Susu UHT', 'non_bean', 'ml', false);

insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (900, 18.0000, '2026-01-01'),
  (900, 21.5000, '2026-06-01');

select is( public.harga_bahan(900, '2026-03-15'), 18.0000,
           'harga Maret memakai baris Januari' );
select is( public.harga_bahan(900, '2026-07-01'), 21.5000,
           'harga Juli memakai baris Juni' );
select is( public.harga_bahan(900, '2025-12-31'), null,
           'sebelum harga pertama mengembalikan null' );

-- satu bahan tidak boleh punya dua harga di tanggal yang sama
select throws_ok(
  $$ insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari)
     values (900, 25.0000, '2026-06-01') $$,
  '23505', null, 'harga ganda di tanggal sama ditolak'
);

select * from finish();
rollback;
