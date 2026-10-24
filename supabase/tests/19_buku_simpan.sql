begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(25);

select has_function('public', 'simpan_buku', 'simpan_buku() ada');

select tes_buat_pengguna('71111111-1111-1111-1111-111111111111', 'owner', 'owner');
select tes_buat_pengguna('72222222-2222-2222-2222-222222222222', 'kasir', 'kasir');

-- Fixture: produk BUKAN buku (kategori 'lain') berharga tetap di atas bahan 'barang'.
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
values (919001, 'Barang Non Buku', 'barang', 'pcs', true);
insert into public.produk (id, nama, kategori, aktif, harga_mode, harga_tetap) overriding system value
values (919001, 'Produk Non Buku', 'lain', true, 'tetap', 5000);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari, dibuat_oleh) overriding system value
values (919001, 919001, 1, current_date, '71111111-1111-1111-1111-111111111111');
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
values (919001, 'tetap', 919001, 1);

-- Hak akses diperiksa lewat katalog, bukan lewat pemanggilan sebagai anon
-- (badan function juga melempar 42501, jadi throws_ok tidak membuktikan grant).
select ok(
  not has_function_privilege('anon',
        'public.simpan_buku(text,text,text,numeric,numeric,bigint,boolean)', 'execute'),
  'anon tidak punya EXECUTE di simpan_buku()'
);

-- Pemanggil tanpa auth.uid() harus ditolak (null-safe).
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select public.simpan_buku('X', null, null, 1, 2) $$,
  '42501', null, 'pemanggil tanpa auth.uid() ditolak'
);
reset role;

select tes_jadi('72222222-2222-2222-2222-222222222222');
select throws_ok(
  $$ select public.simpan_buku('X', null, null, 1, 2) $$,
  '42501', null, 'kasir ditolak'
);
reset role;

-- ---------------------------------------------------------------------------
-- Owner membuat buku
-- ---------------------------------------------------------------------------
select tes_jadi('71111111-1111-1111-1111-111111111111');

select lives_ok(
  $$ select public.simpan_buku('Atomic Habits', 'James Clear', '9780735211292', 60000, 95000) $$,
  'owner membuat buku'
);
select is((select harga_beli from public.v_buku where judul = 'Atomic Habits'), 60000::numeric,
  'v_buku: harga beli awal');
select is((select harga_jual from public.v_buku where judul = 'Atomic Habits'), 95000::numeric,
  'v_buku: harga jual');
select is((select stok from public.v_buku where judul = 'Atomic Habits'), 0::numeric,
  'v_buku: stok awal nol');
select is((select hpp from public.v_harga_produk where produk_nama = 'Atomic Habits'), 60000::numeric,
  'HPP buku = harga beli');
select is((select harga_jual from public.v_harga_produk where produk_nama = 'Atomic Habits'), 95000::numeric,
  'papan menu memuat buku dengan harga tetap');

-- ISBN unik bila diisi; tanpa ISBN boleh banyak; string kosong = NULL.
select throws_ok(
  $$ select public.simpan_buku('Lain', null, '9780735211292', 1, 2) $$,
  '23505', null, 'ISBN ganda ditolak'
);
select lives_ok(
  $$ select public.simpan_buku('Tanpa Isbn A', null, null, 1, 2),
            public.simpan_buku('Tanpa Isbn B', null, '  ', 1, 2) $$,
  'dua buku tanpa ISBN diterima'
);
select is((select isbn from public.v_buku where judul = 'Tanpa Isbn B'), null,
  'ISBN kosong disimpan sebagai NULL');

-- Atomik: harga jual melebihi numeric(14,2) gagal di tahap produk, setelah
-- bahan dan bahan_harga sempat ditulis; semuanya harus lenyap.
select throws_ok(
  $$ select public.simpan_buku('Gagal Atomik', null, null, 1, 1000000000000000) $$,
  '22003', null, 'pembuatan yang gagal di tengah ditolak'
);
select is_empty(
  $$ select 1 from public.bahan where nama = 'Gagal Atomik'
     union all select 1 from public.produk where nama = 'Gagal Atomik' $$,
  'pembuatan gagal tidak meninggalkan bahan atau produk yatim'
);

-- ---------------------------------------------------------------------------
-- Ubah: judul, harga jual; harga beli NULL = tidak berubah
-- ---------------------------------------------------------------------------
select lives_ok(
  $$ select public.simpan_buku('Atomic Habits Edisi 2', 'James Clear', null, null, 100000,
       (select bahan_id from public.v_buku where judul = 'Atomic Habits'), null) $$,
  'owner mengubah buku'
);
select is((select harga_jual from public.v_buku where judul = 'Atomic Habits Edisi 2'), 100000::numeric,
  'harga jual berubah');
select is((select harga_beli from public.v_buku where judul = 'Atomic Habits Edisi 2'), 60000::numeric,
  'harga beli tidak berubah saat NULL');
select is((select count(*)::int from public.v_harga_produk where produk_nama = 'Atomic Habits Edisi 2'), 1,
  'nama produk di papan ikut berubah');

-- Nonaktifkan: hilang dari papan, tetap ada di v_buku.
select lives_ok(
  $$ select public.simpan_buku('Atomic Habits Edisi 2', 'James Clear', null, null, 100000,
       (select bahan_id from public.v_buku where judul = 'Atomic Habits Edisi 2'), false) $$,
  'owner menonaktifkan buku'
);
select is((select aktif from public.v_buku where judul = 'Atomic Habits Edisi 2'), false,
  'v_buku menandai nonaktif');
select is((select count(*)::int from public.v_harga_produk where produk_nama = 'Atomic Habits Edisi 2'), 0,
  'buku nonaktif tidak muncul di papan menu');

-- Cakupan: hanya produk kategori 'buku'.
select is_empty(
  $$ select 1 from public.v_buku where bahan_id = 919001 or judul = 'Produk Non Buku' $$,
  'produk non-buku tidak muncul di v_buku'
);
select throws_ok(
  $$ select public.simpan_buku('Dibajak', null, null, null, 1, 919001, null) $$,
  'P0020', null, 'simpan_buku menolak bahan milik produk non-buku'
);
reset role;

-- v_buku: anon tidak boleh; kasir boleh membaca.
select ok(not has_table_privilege('anon', 'public.v_buku', 'select'), 'anon tidak bisa membaca v_buku');

select * from finish();
rollback;
