begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(13);

select has_function('public', 'catat_stok_awal_bean', 'catat_stok_awal_bean() ada');

select tes_buat_pengguna('82222222-2222-2222-2222-222222222221', 'owner', 'owner');
select tes_buat_pengguna('82222222-2222-2222-2222-222222222222', 'kasir', 'kasir');
insert into public.bean_varian (id, nama, jenis) overriding system value
  values (927002, 'Varian Stok Awal', 'filter');

select ok(
  not has_function_privilege('anon',
        'public.catat_stok_awal_bean(text,text,text,date,bigint,numeric,numeric)', 'execute'),
  'anon tidak punya EXECUTE di catat_stok_awal_bean()'
);

select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select public.catat_stok_awal_bean('X', null, null, null, 927002, 100, 300) $$,
  '42501', null, 'pemanggil tanpa auth.uid() ditolak'
);
reset role;

select tes_jadi('82222222-2222-2222-2222-222222222222');
select throws_ok(
  $$ select public.catat_stok_awal_bean('X', null, null, null, 927002, 100, 300) $$,
  '42501', null, 'kasir ditolak'
);
reset role;

select tes_jadi('82222222-2222-2222-2222-222222222221');
select throws_ok(
  $$ select public.catat_stok_awal_bean('Lot Nol', null, null, null, 927002, 0, 300) $$,
  'P0004', null, 'gram nol ditolak'
);
select throws_ok(
  $$ select public.catat_stok_awal_bean('Lot Gratis', null, null, null, 927002, 100, 0) $$,
  'P0021', null, 'harga per gram nol ditolak'
);
reset role;

create temp table kas_sebelum as select count(*) as n from public.kas_gerakan;

select tes_jadi('82222222-2222-2222-2222-222222222221');
create temp table lot_baru as
  select public.catat_stok_awal_bean('Gayo Wine', 'Roaster A', 'natural',
                                     current_date - 7, 927002, 250.5, 295) as id;
reset role;

select is((select jenis from public.bahan where id = (select id from lot_baru)), 'bean',
          'lot tercatat sebagai bean');
select ok((select lacak_stok from public.bahan where id = (select id from lot_baru)),
          'lot dilacak stoknya');
select is(public.harga_bahan((select id from lot_baru)), 295::numeric,
          'harga per gram tersimpan');
select results_eq(
  $$ select jenis, jumlah from public.stok_gerakan where bahan_id = (select id from lot_baru) $$,
  $$ values ('awal'::text, 250.5::numeric(14,3)) $$,
  'satu gerakan stok jenis awal sebesar gram'
);
select is((select count(*) from public.kas_gerakan), (select n from kas_sebelum),
          'stok awal tidak menulis kas');
select is((select stok from public.v_stok_bahan where id = (select id from lot_baru)),
          250.5::numeric, 'stok lot = gram hasil timbang');
select is((select varian_id from public.bahan where id = (select id from lot_baru)), 927002::bigint,
          'lot tercatat dengan varian yang dipilih');

select * from finish();
rollback;
