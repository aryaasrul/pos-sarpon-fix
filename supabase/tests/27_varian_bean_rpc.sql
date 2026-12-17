begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(30);

-- ---------------------------------------------------------------------------
-- Hak akses
-- ---------------------------------------------------------------------------
select ok(not has_function_privilege('anon', 'public.simpan_varian_bean(bigint,text,text,boolean)', 'execute'),
  'anon tanpa EXECUTE simpan_varian_bean');
select ok(not has_function_privilege('anon', 'public.atur_menu_bean(bigint,jsonb)', 'execute'),
  'anon tanpa EXECUTE atur_menu_bean');
select ok(not has_function_privilege('anon',
  'public.ubah_lot_bean(bigint,text,bigint,text,text,date,numeric,boolean)', 'execute'),
  'anon tanpa EXECUTE ubah_lot_bean');
select ok(not has_function_privilege('anon',
  'public.catat_pembelian_bean(text,text,text,date,numeric,numeric,bigint,bigint)', 'execute'),
  'anon tanpa EXECUTE catat_pembelian_bean');
select ok(not has_function_privilege('anon',
  'public.catat_stok_awal_bean(text,text,text,date,bigint,numeric,numeric)', 'execute'),
  'anon tanpa EXECUTE catat_stok_awal_bean');
select hasnt_function('public', 'catat_pembelian_bean',
  array['text','text','text','date','numeric','numeric','bigint','text'], 'tanda tangan lama pembelian dihapus');
select hasnt_function('public', 'catat_stok_awal_bean',
  array['text','text','text','date','text','numeric','numeric'], 'tanda tangan lama stok awal dihapus');

-- ---------------------------------------------------------------------------
-- Fixture
-- ---------------------------------------------------------------------------
select tes_buat_pengguna('87777777-7777-7777-7777-777777777771', 'owner', 'owner');
select tes_buat_pengguna('87777777-7777-7777-7777-777777777772', 'kasir', 'kasir');
insert into public.produk (id, nama, kategori) overriding system value values
  (927201, 'Menu Kopi', 'uji'),
  (927202, 'Menu Teh',  'uji');
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value values
  (927301, 927201, 1, current_date - 1),
  (927302, 927202, 1, current_date - 1);
insert into public.bahan (id, nama, jenis, satuan) overriding system value values
  (927100, 'Daun Teh', 'non_bean', 'gram');
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (927301, 'bean',  null,   18),
  (927302, 'tetap', 927100, 5);

select tes_jadi('87777777-7777-7777-7777-777777777772');
select throws_ok($$ select public.simpan_varian_bean(null, 'Kasir Coba', 'espresso', true) $$,
  '42501', null, 'kasir tidak bisa menyimpan varian');
select throws_ok($$ select public.atur_menu_bean(927201, '[]'::jsonb) $$,
  '42501', null, 'kasir tidak bisa mengatur daftar bean');
reset role;

-- ---------------------------------------------------------------------------
-- simpan_varian_bean
-- ---------------------------------------------------------------------------
select tes_jadi('87777777-7777-7777-7777-777777777771');
create temp table v as select
  public.simpan_varian_bean(null, 'Bajawa Uji', 'espresso', true) as a,
  public.simpan_varian_bean(null, 'Kuro Uji',   'filter',   true) as b,
  public.simpan_varian_bean(null, 'Lama Uji',   'espresso', false) as mati;
select throws_ok($$ select public.simpan_varian_bean(null, 'bajawa uji', 'filter', true) $$,
  '23505', null, 'nama varian ganda ditolak');
select throws_ok($$ select public.simpan_varian_bean(null, 'Musiman', 'seasonal', true) $$,
  'P0030', null, 'jenis varian tidak dikenal ditolak');
select lives_ok($$ select public.simpan_varian_bean((select b from v), 'Kuro Uji 2', 'lainnya', true) $$,
  'varian bisa diubah');
reset role;
select results_eq($$ select nama, jenis from public.bean_varian where id = (select b from v) $$,
  $$ values ('Kuro Uji 2'::text, 'lainnya'::text) $$, 'perubahan nama dan jenis tersimpan');

-- ---------------------------------------------------------------------------
-- atur_menu_bean
-- ---------------------------------------------------------------------------
select tes_jadi('87777777-7777-7777-7777-777777777771');
select is(public.atur_menu_bean(927201,
  format('[{"varian_id":%s,"gram":18},{"varian_id":%s,"gram":25}]', (select a from v), (select b from v))::jsonb),
  2, 'daftar bean dua varian tersimpan');
select throws_ok($$ select public.atur_menu_bean(927202, format('[{"varian_id":%s,"gram":18}]', (select a from v))::jsonb) $$,
  'P0028', null, 'menu tanpa slot bean ditolak');
select throws_ok($$ select public.atur_menu_bean(927201,
  format('[{"varian_id":%s,"gram":18},{"varian_id":%s,"gram":20}]', (select a from v), (select a from v))::jsonb) $$,
  'P0029', null, 'varian ganda ditolak');
select throws_ok($$ select public.atur_menu_bean(927201, format('[{"varian_id":%s,"gram":0}]', (select a from v))::jsonb) $$,
  'P0029', null, 'gram nol ditolak');
select throws_ok($$ select public.atur_menu_bean(927201, format('[{"varian_id":%s,"gram":18}]', (select mati from v))::jsonb) $$,
  'P0027', null, 'varian nonaktif yang belum terdaftar ditolak');
reset role;
select is((select count(*)::int from public.menu_bean where produk_id = 927201), 2,
  'daftar lama utuh setelah penolakan');

-- Varian yang sudah terdaftar lalu dinonaktifkan tetap boleh dipertahankan.
update public.bean_varian set aktif = false where id = (select b from v);
select tes_jadi('87777777-7777-7777-7777-777777777771');
select lives_ok($$ select public.atur_menu_bean(927201,
  format('[{"varian_id":%s,"gram":18},{"varian_id":%s,"gram":22}]', (select a from v), (select b from v))::jsonb) $$,
  'varian nonaktif yang sudah terdaftar boleh tetap di daftar');
select is(public.atur_menu_bean(927201, '[]'::jsonb), 0, 'daftar kosong mengosongkan menu');
reset role;
select is((select count(*)::int from public.menu_bean where produk_id = 927201), 0, 'menu tanpa daftar bean');

-- ---------------------------------------------------------------------------
-- Lot baru wajib varian aktif; ubah_lot_bean
-- ---------------------------------------------------------------------------
select tes_jadi('87777777-7777-7777-7777-777777777771');
select throws_ok($$ select public.catat_stok_awal_bean('Lot Mati', null, null, null, (select mati from v), 100, 300) $$,
  'P0027', null, 'stok awal dengan varian nonaktif ditolak');
create temp table lot as
  select public.catat_stok_awal_bean('Lot Uji', null, null, null, (select a from v), 500, 300) as id;
-- Harga hari ini sudah ada (300, dari stok awal): ubah harga hari yang sama memperbarui barisnya.
select lives_ok($$ select public.ubah_lot_bean((select id from lot), 'Lot Uji Baru', (select a from v),
  'Roaster B', 'washed', current_date - 3, 350, true) $$, 'ubah lot di hari yang sama dengan harga terakhir');
select throws_ok($$ select public.ubah_lot_bean((select id from lot), 'Lot Uji Baru', (select mati from v),
  null, null, null, 350, true) $$, 'P0027', null, 'pindah ke varian nonaktif ditolak');
select throws_ok($$ select public.ubah_lot_bean(927100, 'Teh', (select a from v), null, null, null, 10, true) $$,
  'P0031', null, 'bahan bukan bean ditolak');
reset role;

select is(public.harga_bahan((select id from lot)), 350::numeric, 'harga berlaku hari ini = 350');
select is((select count(*)::int from public.bahan_harga where bahan_id = (select id from lot)), 1,
  'harga hari yang sama diperbarui, bukan baris kedua');
select results_eq($$ select nama, roaster, proses, tgl_roast from public.bahan where id = (select id from lot) $$,
  $$ values ('Lot Uji Baru'::text, 'Roaster B'::text, 'washed'::text, current_date - 3) $$,
  'data lot tersimpan');

-- Harga tanggal lalu tidak berubah ketika harga diubah hari ini.
update public.bahan_harga set berlaku_dari = current_date - 10 where bahan_id = (select id from lot);
select tes_jadi('87777777-7777-7777-7777-777777777771');
select public.ubah_lot_bean((select id from lot), 'Lot Uji Baru', (select a from v), null, null, null, 400, true);
reset role;
select is(public.harga_bahan((select id from lot), current_date - 5), 350::numeric, 'harga tanggal lalu tetap 350');

select * from finish();
rollback;
