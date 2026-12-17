begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(10);

select has_table('public', 'stok_gerakan', 'tabel stok_gerakan ada');
select has_view('public', 'v_stok_bahan', 'view v_stok_bahan ada');

insert into public.bahan (id, nama, jenis, satuan, lacak_stok, varian_id) overriding system value
  values (910, 'Gayo Lot Juni', 'bean', 'gram', true, tes_varian());

-- arah harus sesuai jenis
select throws_ok(
  $$ insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (910, 'beli', -100) $$,
  '23514', null, 'beli dengan jumlah negatif ditolak'
);
select throws_ok(
  $$ insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (910, 'waste', 100) $$,
  '23514', null, 'waste dengan jumlah positif ditolak'
);
select throws_ok(
  $$ insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (910, 'beli', 0) $$,
  '23514', null, 'jumlah nol ditolak'
);

-- saldo adalah hasil penjumlahan
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values
  (910, 'beli',   1000),
  (910, 'jual',    -18),
  (910, 'waste',   -36),
  (910, 'opname',  -12);

select is( (select stok from public.v_stok_bahan where id = 910), 934::numeric,
           'saldo = 1000 - 18 - 36 - 12' );

-- bahan tanpa gerakan sama sekali harus tetap muncul di v_stok_bahan
-- dengan saldo 0, bukan hilang (left join, bukan inner join)
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (911, 'Susu Zero Gerakan', 'non_bean', 'ml', true);

select is( (select count(*) from public.v_stok_bahan where id = 911), 1::bigint,
           'bahan tanpa gerakan tetap muncul di v_stok_bahan' );
select is( (select stok from public.v_stok_bahan where id = 911), 0::numeric,
           'bahan tanpa gerakan bersaldo 0' );

-- append-only: UPDATE dan DELETE ditolak di lapisan database
select throws_ok(
  $$ update public.stok_gerakan set jumlah = 999 where bahan_id = 910 $$,
  'P0001', null, 'UPDATE pada stok_gerakan ditolak'
);
select throws_ok(
  $$ delete from public.stok_gerakan where bahan_id = 910 $$,
  'P0001', null, 'DELETE pada stok_gerakan ditolak'
);

select * from finish();
rollback;
