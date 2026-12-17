begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(12);

select has_table('public', 'bean_varian', 'tabel bean_varian ada');
select has_table('public', 'menu_bean', 'tabel menu_bean ada');
select has_column('public', 'bahan', 'varian_id', 'bahan.varian_id ada');

select ok(not has_table_privilege('anon', 'public.bean_varian', 'select'), 'anon tidak bisa membaca bean_varian');
select ok(not has_table_privilege('anon', 'public.menu_bean', 'select'), 'anon tidak bisa membaca menu_bean');

insert into public.bean_varian (id, nama, jenis) overriding system value values (925001, 'Varian Uji', 'espresso');

select throws_ok($$ insert into public.bean_varian (nama, jenis) values ('varian uji ', 'filter') $$,
  '23505', null, 'nama varian ganda (beda huruf/spasi) ditolak');
select throws_ok($$ insert into public.bean_varian (nama, jenis) values ('Musiman', 'seasonal') $$,
  '23514', null, 'jenis varian tidak dikenal ditolak');
select throws_ok($$ insert into public.bahan (nama, jenis, satuan, lacak_stok) values ('Lot Tanpa Varian', 'bean', 'gram', true) $$,
  '23514', null, 'lot bean tanpa varian ditolak');
select throws_ok($$ insert into public.bahan (nama, jenis, satuan, varian_id) values ('Susu', 'non_bean', 'ml', 925001) $$,
  '23514', null, 'bahan non-bean dengan varian ditolak');

insert into public.produk (id, nama, kategori, aktif) overriding system value values (925001, 'Menu Uji', 'uji', true);
select throws_ok($$ insert into public.menu_bean (produk_id, varian_id, gram) values (925001, 925001, 0) $$,
  '23514', null, 'takaran 0 ditolak');

-- Kasir hanya boleh membaca: RLS kelola menolak tulisannya.
select tes_buat_pengguna('85555555-5555-5555-5555-555555555552', 'kasir', 'kasir');
select tes_jadi('85555555-5555-5555-5555-555555555552');
select throws_ok($$ insert into public.menu_bean (produk_id, varian_id, gram) values (925001, 925001, 18) $$,
  '42501', null, 'kasir tidak bisa menulis menu_bean');
select ok((select count(*) from public.bean_varian where id = 925001) = 1, 'kasir bisa membaca bean_varian');
reset role;

select * from finish();
rollback;
