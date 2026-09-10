begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(12);

select has_table('public', 'kas_wadah', 'tabel kas_wadah ada');
select has_table('public', 'kas_kategori', 'tabel kas_kategori ada');
select has_table('public', 'kas_gerakan', 'tabel kas_gerakan ada');
select has_table('public', 'tutup_kasir', 'tabel tutup_kasir ada');
select has_view('public', 'v_saldo_kas', 'view v_saldo_kas ada');

select is( (select count(*) from public.kas_kategori), 14::bigint,
           'seed kas_kategori berisi 14 baris' );

select is(
  (select tipe_akun from public.kas_kategori where kode = 'belanja_bahan'),
  'persediaan',
  'belanja_bahan bertipe persediaan, bukan beban'
);

insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (600, 'Laci', 'tunai');

insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah) values
  (600, 'saldo_awal',    500000),
  (600, 'penjualan',      75000),
  (600, 'belanja_bahan', -200000);

select is( (select saldo from public.v_saldo_kas where id = 600), 375000::numeric,
           'saldo = 500000 + 75000 - 200000' );

-- append-only: UPDATE dan DELETE ditolak di lapisan database
select throws_ok(
  $$ update public.kas_gerakan set jumlah = 1 where wadah_id = 600 $$,
  'P0001', null, 'UPDATE pada kas_gerakan ditolak'
);
select throws_ok(
  $$ delete from public.kas_gerakan where wadah_id = 600 $$,
  'P0001', null, 'DELETE pada kas_gerakan ditolak'
);

-- wadah tanpa gerakan sama sekali harus tetap muncul di v_saldo_kas
-- dengan saldo 0, bukan hilang (left join, bukan inner join)
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (601, 'Rekening Tanpa Gerakan', 'bank');

select is( (select count(*) from public.v_saldo_kas where id = 601), 1::bigint,
           'wadah tanpa gerakan tetap muncul di v_saldo_kas' );
select is( (select saldo from public.v_saldo_kas where id = 601), 0::numeric,
           'wadah tanpa gerakan bersaldo 0' );

select * from finish();
rollback;
