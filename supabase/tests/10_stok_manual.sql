begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(21);

select has_function('public', 'catat_opname', 'catat_opname() ada');
select has_function('public', 'catat_keluar_stok', 'catat_keluar_stok() ada');

-- ---------------------------------------------------------------------------
-- Hak akses: kedua RPC SECURITY DEFINER menembus RLS, jadi anon sama sekali
-- tidak boleh bisa memanggilnya. Diperiksa langsung ke katalog, BUKAN lewat
-- pemanggilan sebagai anon -- badan function juga menolak pemanggil tanpa
-- identitas dengan errcode-nya sendiri, jadi test lewat pemanggilan akan
-- lolos baik revoke-nya ada maupun tidak.
-- ---------------------------------------------------------------------------
select ok(
  not has_function_privilege('anon', 'public.catat_opname(bigint,numeric,text)', 'execute'),
  'anon tidak punya EXECUTE di catat_opname()'
);
select ok(
  not has_function_privilege('anon',
        'public.catat_keluar_stok(bigint,numeric,text,text)', 'execute'),
  'anon tidak punya EXECUTE di catat_keluar_stok()'
);

select tes_buat_pengguna('66666666-6666-6666-6666-666666666666', 'kasir', 'kasir');

-- ---------------------------------------------------------------------------
-- Fixture 1: bahan 940, saldo awal 1000 gram lewat 'beli', lalu waste 36
-- (jual sistem harus 964), lalu opname fisik 940 -> selisih -24.
-- ---------------------------------------------------------------------------
insert into public.bahan (id, nama, jenis, satuan, lacak_stok, varian_id) overriding system value
  values (940, 'Gayo Lot Juni', 'bean', 'gram', true, tes_varian());
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (940, 'beli', 1000);

select tes_jadi('66666666-6666-6666-6666-666666666666');
select public.catat_keluar_stok(940, 36, 'waste', 'dial-in pagi') as waste_id \gset
select public.catat_opname(940, 940, 'timbang 8 Sep') as selisih_940 \gset
reset role;

-- 1000 − 36 = 964 menurut sistem; fisik 940 → selisih −24
select is( (select stok from public.v_stok_bahan where id = 940), 940::numeric,
           'setelah opname, stok sistem = hasil timbang fisik' );

select is(
  (select jumlah from public.stok_gerakan where bahan_id = 940 and jenis = 'opname'),
  -24::numeric,
  'selisih opname tercatat sebagai −24'
);

select is( :selisih_940::numeric, -24::numeric,
  'catat_opname mengembalikan selisih yang sama dengan baris yang ditulis' );

select is(
  (select jumlah from public.stok_gerakan where id = :waste_id),
  -36::numeric,
  'catat_keluar_stok menulis jumlah negatif, arah keluar ditentukan sistem bukan caller' );

-- ---------------------------------------------------------------------------
-- Fixture 2: arah sebaliknya -- fisik LEBIH BANYAK dari saldo sistem. Ledger
-- append-only tidak melarang selisih positif untuk jenis 'opname' (lihat
-- constraint arah_sesuai_jenis), jadi kedua arah harus bekerja.
-- ---------------------------------------------------------------------------
insert into public.bahan (id, nama, jenis, satuan, lacak_stok, varian_id) overriding system value
  values (941, 'Toraja Lot Agustus', 'bean', 'gram', true, tes_varian());
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (941, 'beli', 500);

select tes_jadi('66666666-6666-6666-6666-666666666666');
select public.catat_opname(941, 530, 'timbang ulang') as selisih_941 \gset
reset role;

select is( :selisih_941::numeric, 30::numeric,
  'fisik lebih banyak dari sistem -> catat_opname mengembalikan selisih positif' );

select is(
  (select jumlah from public.stok_gerakan where bahan_id = 941 and jenis = 'opname'),
  30::numeric,
  'selisih positif tersimpan sebagai baris opname bertanda +' );

select is( (select stok from public.v_stok_bahan where id = 941), 530::numeric,
  'stok sistem bahan 941 = hasil timbang fisik setelah opname naik' );

-- Fisik SAMA dengan sistem: tidak boleh menulis baris apa pun. Ledger
-- append-only + check (jumlah <> 0) di stok_gerakan berarti baris selisih nol
-- tidak boleh pernah dicoba ditulis.
select tes_jadi('66666666-6666-6666-6666-666666666666');
select public.catat_opname(941, 530, 'cek ulang, tidak berubah') as selisih_941_lagi \gset
reset role;

select is( :selisih_941_lagi::numeric, 0::numeric,
  'fisik sama dengan sistem -> catat_opname mengembalikan 0' );

select is(
  (select count(*)::int from public.stok_gerakan where bahan_id = 941),
  2,
  'fisik sama dengan sistem -> tidak ada baris ledger baru yang ditulis' );

-- ---------------------------------------------------------------------------
-- Bahan yang tidak dilacak stoknya tidak boleh diopname sama sekali --
-- v_stok_bahan hanya mengagregasi bahan dengan lacak_stok, jadi lookup-nya
-- NULL dan RPC harus menolak dengan errcode-nya sendiri, bukan diam-diam
-- memperlakukan saldo sebagai 0.
-- ---------------------------------------------------------------------------
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (942, 'Gelas Kertas 8oz', 'non_bean', 'pcs', false);

select tes_jadi('66666666-6666-6666-6666-666666666666');
select throws_ok(
  $$ select public.catat_opname(942, 100, null) $$,
  'P0006', null, 'opname pada bahan yang tidak dilacak stoknya ditolak'
);
reset role;

-- Bahan yang sama sekali tidak ada (bukan sekadar tidak dilacak) harus
-- ditolak dengan pesan/errcode yang berbeda dari P0006 -- "tidak dilacak
-- stoknya" menyesatkan kalau baris bahannya sendiri tidak pernah ada.
select tes_jadi('66666666-6666-6666-6666-666666666666');
select throws_ok(
  $$ select public.catat_opname(999999, 100, null) $$,
  'P0008', null, 'opname pada bahan_id yang tidak ada sama sekali ditolak, bukan P0006'
);
reset role;

-- Jumlah fisik negatif tidak masuk akal dan harus ditolak -- ini satu-
-- satunya input yang diketik manusia sambil menghitung stok di rak, jadi
-- salah ketik "-5" untuk "5" adalah kesalahan yang realistis.
select tes_jadi('66666666-6666-6666-6666-666666666666');
select throws_ok(
  $$ select public.catat_opname(940, -1, null) $$,
  'P0007', null, 'jumlah fisik negatif ditolak oleh catat_opname'
);
reset role;

-- NOL, sebaliknya, harus TETAP VALID: rak yang ternyata kosong adalah hasil
-- opname yang sah, dan koreksinya paling penting justru di titik ini.
insert into public.bahan (id, nama, jenis, satuan, lacak_stok, varian_id) overriding system value
  values (943, 'Kenya Lot Mei', 'bean', 'gram', true, tes_varian());
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (943, 'beli', 50);

select tes_jadi('66666666-6666-6666-6666-666666666666');
select public.catat_opname(943, 0, 'rak kosong') as selisih_943 \gset
reset role;

select is( :selisih_943::numeric, -50::numeric,
  'fisik nol tetap opname yang sah -> selisih dihitung terhadap saldo sistem' );

select is(
  (select jumlah from public.stok_gerakan where bahan_id = 943 and jenis = 'opname'),
  -50::numeric,
  'opname dengan fisik nol tetap menulis baris koreksi ke ledger' );

-- Jumlah nol/negatif ditolak: arah keluar ditentukan sistem (selalu negatif),
-- bukan oleh tanda yang dikirim caller.
select tes_jadi('66666666-6666-6666-6666-666666666666');
select throws_ok(
  $$ select public.catat_keluar_stok(940, 0, 'waste', null) $$,
  'P0004', null, 'jumlah nol/negatif ditolak di catat_keluar_stok'
);
reset role;

-- Pemanggil authenticated tanpa klaim sub (auth.uid() NULL) ditolak.
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select public.catat_opname(940, 900, null) $$,
  '42501', null, 'pemanggil tanpa auth.uid() ditolak oleh catat_opname'
);
reset role;

-- jenis di luar daftar ditolak
select tes_jadi('66666666-6666-6666-6666-666666666666');
select throws_ok(
  $$ select public.catat_keluar_stok(940, 10, 'jual', 'curang') $$,
  'P0005', null, 'jenis jual tidak boleh lewat catat_keluar_stok'
);
reset role;

select * from finish();
rollback;
