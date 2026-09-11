begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(6);

select has_table('public', 'transaksi', 'tabel transaksi ada');
select has_table('public', 'transaksi_item', 'tabel transaksi_item ada');

select hasnt_column('public', 'transaksi', 'payment_method',
  'tidak ada kolom payment_method — wadah kas yang menentukan metode bayar');

-- nomor unik dan berformat
select matches( public.nomor_transaksi(), '^TRX-\d{8}-\d{6}$',
                'nomor transaksi berformat TRX-YYYYMMDD-NNNNNN' );
select isnt( public.nomor_transaksi(), public.nomor_transaksi(),
             'dua pemanggilan menghasilkan nomor berbeda' );

-- kolom generated menghitung sendiri
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (601, 'Laci', 'tunai');
insert into public.produk (id, nama, kategori) overriding system value
  values (801, 'V60', 'manual brew');
insert into public.transaksi (id, nomor, wadah_id, total) overriding system value
  values (500, 'TRX-20260908-000001', 601, 12000);
insert into public.transaksi_item
  (transaksi_id, produk_id, nama_snapshot, qty, harga_satuan, hpp_satuan)
  values (500, 801, 'V60', 2, 6000, 3875);

select results_eq(
  $$ select total, laba from public.transaksi_item where transaksi_id = 500 $$,
  $$ values (12000::numeric(14,2), 4250::numeric(14,2)) $$,
  'total = harga × qty dan laba = (harga − hpp) × qty'
);

select * from finish();
rollback;
