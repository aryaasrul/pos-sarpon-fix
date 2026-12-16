begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(13);

select has_function('public', 'catat_stok_awal_buku', 'catat_stok_awal_buku() ada');

select tes_buat_pengguna('83333333-3333-3333-3333-333333333331', 'owner', 'owner');
select tes_buat_pengguna('83333333-3333-3333-3333-333333333332', 'kasir', 'kasir');

-- Fixture: tiga buku lewat simpan_buku, plus satu bahan barang yang bukan buku.
select tes_jadi('83333333-3333-3333-3333-333333333331');
-- simpan_buku mengembalikan bahan_id buku, yang dipakai stok awal.
create temp table bh as
  select public.simpan_buku('Buku A', null, null, 10000, 20000, null, null) as a,
         public.simpan_buku('Buku B', null, null, 10000, 20000, null, null) as b,
         public.simpan_buku('Buku C', null, null, 10000, 20000, null, null) as c;
reset role;
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
values (929001, 'Barang Non Buku', 'barang', 'pcs', true);
-- Buku C sudah punya riwayat stok.
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values ((select c from bh), 'opname', 1);

select ok(
  not has_function_privilege('anon', 'public.catat_stok_awal_buku(jsonb)', 'execute'),
  'anon tidak punya EXECUTE di catat_stok_awal_buku()'
);

select tes_jadi('83333333-3333-3333-3333-333333333332');
select throws_ok($$ select public.catat_stok_awal_buku('[]'::jsonb) $$, '42501', null, 'kasir ditolak');
reset role;

select tes_jadi('83333333-3333-3333-3333-333333333331');
select throws_ok($$ select public.catat_stok_awal_buku('[]'::jsonb) $$,
  'P0024', null, 'array kosong ditolak');
select throws_ok(format($$ select public.catat_stok_awal_buku('[{"bahan_id":%s,"jumlah":1},{"bahan_id":%s,"jumlah":2}]') $$,
  (select a from bh), (select a from bh)), 'P0024', null, 'bahan_id ganda ditolak');
select throws_ok(format($$ select public.catat_stok_awal_buku('[{"bahan_id":%s,"jumlah":0}]') $$,
  (select a from bh)), 'P0024', null, 'jumlah nol ditolak');
select throws_ok(format($$ select public.catat_stok_awal_buku('[{"bahan_id":%s,"jumlah":2.5}]') $$,
  (select a from bh)), 'P0024', null, 'jumlah pecahan ditolak');
select throws_ok($$ select public.catat_stok_awal_buku('[{"bahan_id":929001,"jumlah":1}]') $$,
  'P0022', null, 'bahan yang bukan buku ditolak');
select throws_ok(format($$ select public.catat_stok_awal_buku('[{"bahan_id":%s,"jumlah":3},{"bahan_id":%s,"jumlah":1}]') $$,
  (select a from bh), (select c from bh)), 'P0023', null, 'buku yang sudah punya riwayat stok ditolak');
reset role;

select is_empty(format($$ select 1 from public.stok_gerakan where bahan_id = %s $$, (select a from bh)),
  'penolakan membatalkan seluruh panggilan: buku A tidak tersimpan');

create temp table kas_sebelum as select count(*) as n from public.kas_gerakan;
select tes_jadi('83333333-3333-3333-3333-333333333331');
select is(public.catat_stok_awal_buku(format('[{"bahan_id":%s,"jumlah":2},{"bahan_id":%s,"jumlah":1}]',
  (select a from bh), (select b from bh))::jsonb), 2, 'dua buku tersimpan');
reset role;

select results_eq(
  format($$ select bahan_id, jenis, jumlah from public.stok_gerakan where bahan_id in (%s, %s) order by bahan_id $$,
         (select a from bh), (select b from bh)),
  format($$ values (%s::bigint, 'awal'::text, 2::numeric(14,3)), (%s::bigint, 'awal'::text, 1::numeric(14,3)) $$,
         (select a from bh), (select b from bh)),
  'gerakan stok jenis awal sesuai jumlah'
);
select is((select count(*) from public.kas_gerakan), (select n from kas_sebelum),
          'stok awal buku tidak menulis kas');

select * from finish();
rollback;
