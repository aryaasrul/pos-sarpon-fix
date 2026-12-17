begin;
select plan(3);

select has_column('public', 'bahan', 'ambang_stok', 'kolom ambang_stok ada');
select has_view('public', 'v_stok_menipis', 'view v_stok_menipis ada');

insert into public.bahan (id, nama, jenis, satuan, lacak_stok, ambang_stok, varian_id)
  overriding system value values
  (960, 'Gayo Tipis', 'bean', 'gram', true, 200, tes_varian()),
  (961, 'Gayo Aman',  'bean', 'gram', true, 200, tes_varian());

insert into public.stok_gerakan (bahan_id, jenis, jumlah) values
  (960, 'beli', 150),
  (961, 'beli', 900);

select results_eq(
  $$ select id from public.v_stok_menipis order by id $$,
  $$ values (960::bigint) $$,
  'hanya bahan di bawah ambang yang muncul'
);

select * from finish();
rollback;
