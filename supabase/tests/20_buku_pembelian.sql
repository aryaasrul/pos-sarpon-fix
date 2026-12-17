begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(19);

select has_function('public', 'catat_pembelian_buku', 'catat_pembelian_buku() ada');

select tes_buat_pengguna('71111111-1111-1111-1111-111111111111', 'owner', 'owner');
select tes_buat_pengguna('72222222-2222-2222-2222-222222222222', 'kasir', 'kasir');
insert into public.shift (dibuka_oleh) values ('71111111-1111-1111-1111-111111111111');
insert into public.kas_wadah (id, nama, jenis) overriding system value values (703, 'Laci', 'tunai');
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah) values (703, 'saldo_awal', 1000000);
insert into public.bahan (id, nama, jenis, satuan, lacak_stok, varian_id) overriding system value
  values (940, 'Bean Bukan Buku', 'bean', 'gram', true, tes_varian());

select tes_jadi('71111111-1111-1111-1111-111111111111');
do $$ begin perform public.simpan_buku('Buku Uji', null, null, 40000, 70000); end $$;
reset role;

-- Baris non-beli yang memakai kunci tetap (untuk uji replay).
insert into public.stok_gerakan (bahan_id, jenis, jumlah, client_request_id)
  values (940, 'koreksi', 1, '82222222-2222-2222-2222-222222222222');

select ok(
  not has_function_privilege('anon',
        'public.catat_pembelian_buku(bigint,integer,numeric,bigint,uuid)', 'execute'),
  'anon tidak punya EXECUTE di catat_pembelian_buku()'
);

select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select public.catat_pembelian_buku(1, 1, 1000, 703, gen_random_uuid()) $$,
  '42501', null, 'pemanggil tanpa auth.uid() ditolak'
);
reset role;

select tes_jadi('72222222-2222-2222-2222-222222222222');
select throws_ok(
  $$ select public.catat_pembelian_buku(1, 1, 1000, 703, gen_random_uuid()) $$,
  '42501', null, 'kasir ditolak'
);
reset role;

select tes_jadi('71111111-1111-1111-1111-111111111111');

select throws_ok(
  $$ select public.catat_pembelian_buku(
       (select bahan_id from public.v_buku where judul = 'Buku Uji'), 0, 1000, 703, gen_random_uuid()) $$,
  'P0004', null, 'jumlah nol ditolak'
);
select throws_ok(
  $$ select public.catat_pembelian_buku(
       (select bahan_id from public.v_buku where judul = 'Buku Uji'), 1, 0, 703, gen_random_uuid()) $$,
  'P0004', null, 'total harga nol ditolak'
);
select throws_ok(
  $$ select public.catat_pembelian_buku(
       (select bahan_id from public.v_buku where judul = 'Buku Uji'), 1, 1000, 703, null) $$,
  '22023', null, 'kunci idempotensi wajib'
);
select throws_ok(
  $$ select public.catat_pembelian_buku(999999, 1, 1000, 703, gen_random_uuid()) $$,
  'P0020', null, 'buku tidak ditemukan'
);
select throws_ok(
  $$ select public.catat_pembelian_buku(940, 1, 1000, 703, gen_random_uuid()) $$,
  'P0020', null, 'bean bukan buku: ditolak'
);

select lives_ok(
  $$ select public.catat_pembelian_buku(
       (select bahan_id from public.v_buku where judul = 'Buku Uji'),
       10, 500000, 703, '81111111-1111-1111-1111-111111111111') $$,
  'owner mencatat pembelian'
);
select is((select stok from public.v_buku where judul = 'Buku Uji'), 10::numeric, 'stok bertambah 10');
select is((select harga_beli from public.v_buku where judul = 'Buku Uji'), 50000::numeric,
  'harga beli = total / jumlah');
select is((select sum(jumlah) from public.kas_gerakan where kategori_kode = 'belanja_bahan'), -500000::numeric,
  'kas wadah berkurang sebesar total');

-- Idempoten: kunci yang sama dua kali = satu pembelian.
select lives_ok(
  $$ select public.catat_pembelian_buku(
       (select bahan_id from public.v_buku where judul = 'Buku Uji'),
       10, 500000, 703, '81111111-1111-1111-1111-111111111111') $$,
  'panggilan ulang dengan kunci sama tidak error'
);
select is((select count(*)::int from public.stok_gerakan
           where client_request_id = '81111111-1111-1111-1111-111111111111'), 1,
  'tetap satu baris stok_gerakan');
select is((select count(*)::int from public.kas_gerakan where kategori_kode = 'belanja_bahan'), 1,
  'tetap satu baris kas_gerakan');

-- Kunci milik baris non-beli tidak boleh memicu replay: insert tetap ditolak unik.
select throws_ok(
  $$ select public.catat_pembelian_buku(
       (select bahan_id from public.v_buku where judul = 'Buku Uji'),
       1, 1000, 703, '82222222-2222-2222-2222-222222222222') $$,
  '23505', null, 'kunci milik baris non-beli tidak memicu replay (insert tetap ditolak unik)'
);

-- Atomik: wadah tidak ada -> FK gagal di langkah terakhir; stok tidak ikut bertambah.
select throws_ok(
  $$ select public.catat_pembelian_buku(
       (select bahan_id from public.v_buku where judul = 'Buku Uji'),
       5, 1000, 999999, gen_random_uuid()) $$,
  '23503', null, 'wadah tidak ada ditolak'
);
select is((select stok from public.v_buku where judul = 'Buku Uji'), 10::numeric,
  'pembelian gagal tidak mengubah stok');
reset role;

select * from finish();
rollback;
