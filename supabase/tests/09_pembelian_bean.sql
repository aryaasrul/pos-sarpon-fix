begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(14);

select has_function('public', 'catat_pembelian_bean', 'catat_pembelian_bean() ada');

-- ---------------------------------------------------------------------------
-- Fixture
-- ---------------------------------------------------------------------------
select tes_buat_pengguna('55555555-5555-5555-5555-555555555555', 'owner', 'owner');
select tes_buat_pengguna('66666666-6666-6666-6666-666666666666', 'kasir', 'kasir');
insert into public.shift (dibuka_oleh) values ('55555555-5555-5555-5555-555555555555');
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (603, 'Laci', 'tunai');
insert into public.bean_varian (id, nama, jenis) overriding system value
  values (927001, 'Varian Pembelian', 'espresso');
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah)
  values (603, 'saldo_awal', 1000000);

-- ---------------------------------------------------------------------------
-- Hak akses: catat_pembelian_bean() adalah SECURITY DEFINER yang menembus RLS,
-- jadi anon sama sekali tidak boleh bisa memanggilnya.
--
-- Hak akses diperiksa langsung ke katalog, BUKAN lewat throws_ok atas
-- pemanggilan sebagai anon: badan function juga raise 42501 untuk pemanggil
-- tanpa peran owner, jadi test lewat pemanggilan akan lolos baik revoke-nya
-- ada maupun tidak -- tidak membuktikan apa-apa soal grant.
-- ---------------------------------------------------------------------------
select ok(
  not has_function_privilege('anon',
        'public.catat_pembelian_bean(text,text,text,date,numeric,numeric,bigint,bigint)',
        'execute'),
  'anon tidak punya EXECUTE di catat_pembelian_bean()'
);

-- Role authenticated tanpa klaim sub (auth.uid() NULL) harus ditolak juga.
-- privat.peran_saya() akan NULL untuk pemanggil ini; pengecekan yang benar
-- HARUS memakai perbandingan yang aman terhadap NULL (mis. IS DISTINCT FROM),
-- bukan `<> 'owner'` polos -- NULL <> 'owner' bernilai NULL, dan `if NULL`
-- di plpgsql tidak pernah meledak, sehingga pemanggil tanpa identitas bisa
-- lolos dari penjagaan "hanya owner".
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select public.catat_pembelian_bean('X', 'Y', 'natural', current_date, 100, 10000, 603, 927001) $$,
  '42501', null, 'pemanggil tanpa auth.uid() ditolak'
);
reset role;

-- Kasir bukan owner: harus ditolak.
select tes_jadi('66666666-6666-6666-6666-666666666666');
select throws_ok(
  $$ select public.catat_pembelian_bean('X', 'Y', 'natural', current_date, 100, 10000, 603, 927001) $$,
  '42501', null, 'kasir ditolak, hanya owner yang boleh mencatat pembelian'
);
reset role;

-- Gram nol/negatif ditolak, dan tidak meninggalkan bahan setengah tercatat.
select tes_jadi('55555555-5555-5555-5555-555555555555');
select throws_ok(
  $$ select public.catat_pembelian_bean('Lot Gagal', 'Y', 'natural', current_date, 0, 10000, 603, 927001) $$,
  'P0004', null, 'gram nol ditolak'
);
reset role;

select is_empty(
  $$ select 1 from public.bahan where nama = 'Lot Gagal' $$,
  'pembelian yang gagal tidak meninggalkan baris bahan'
);

-- Kegagalan di LANGKAH TERAKHIR (kas_gerakan, wadah tidak ada -> pelanggaran
-- FK) harus membatalkan seluruh penulisan sebelumnya dalam function ini --
-- bahan, bahan_harga, dan stok_gerakan yang sudah sempat ditulis di langkah
-- 1-3 ikut lenyap. Ini membuktikan atomisitas seluruh call, bukan cuma bahwa
-- penjagaan di awal function bekerja.
select tes_jadi('55555555-5555-5555-5555-555555555555');
select throws_ok(
  $$ select public.catat_pembelian_bean('Lot Wadah Salah', 'Y', 'natural',
                                        current_date, 500, 50000, 999999, 927001) $$,
  '23503', null, 'wadah kas yang tidak ada ditolak, gagal di langkah terakhir'
);
reset role;

select is_empty(
  $$ select 1 from public.bahan where nama = 'Lot Wadah Salah' $$,
  'kegagalan di langkah kas membatalkan bahan yang sudah ditulis sebelumnya'
);

-- ---------------------------------------------------------------------------
-- Pembelian sah oleh owner.
-- ---------------------------------------------------------------------------
select tes_jadi('55555555-5555-5555-5555-555555555555');
select public.catat_pembelian_bean('Gayo Lot Juli', 'Koeslan', 'natural',
                                   current_date - 7, 1000, 145000, 603, 927001)
  as lot_id \gset
reset role;

select is( (select harga_satuan from public.bahan_harga where bahan_id = :lot_id),
           145.0000::numeric, 'harga per gram = 145000 / 1000' );

select is( (select stok from public.v_stok_bahan where id = :lot_id),
           1000::numeric, 'stok awal lot = 1000 gram' );

select is( (select saldo from public.v_saldo_kas where id = 603),
           855000::numeric, 'kas berkurang 145000' );

select is(
  (select kategori_kode from public.kas_gerakan
   where wadah_id = 603 and jumlah = -145000),
  'belanja_bahan',
  'pengeluaran berkategori belanja_bahan (tipe persediaan, bukan beban)'
);

-- ---------------------------------------------------------------------------
-- Titik buta: harga per gram di atas HANYA diuji lewat pembagian genap
-- (145000 / 1000 = 145.0000 pas). Strategi pembulatan lain (truncate ke skala
-- berbeda, round-half-down, membulatkan operand sebelum dibagi) bisa saja
-- kebetulan mendarat di angka yang sama juga -- test itu sendiri tidak bisa
-- membedakan "pembagian langsung" dari "kebetulan". Kasus di bawah memakai
-- hasil bagi yang TIDAK berhenti (100000 / 750 = 133.333...) supaya hanya
-- pembagian langsung yang disimpan apa adanya oleh numeric(14,4) yang lolos:
-- 133.3333.
-- ---------------------------------------------------------------------------
select tes_jadi('55555555-5555-5555-5555-555555555555');
select public.catat_pembelian_bean('Toraja Lot Agustus', 'Koeslan', 'washed',
                                   current_date - 3, 750, 100000, 603, 927001)
  as lot_id2 \gset
reset role;

select is( (select harga_satuan from public.bahan_harga where bahan_id = :lot_id2),
           133.3333::numeric,
           'harga per gram = 100000 / 750, disimpan apa adanya sebagai 133.3333' );

-- kas_gerakan.jumlah ditulis dari -p_harga_total LANGSUNG di migration, bukan
-- diturunkan ulang dari harga_satuan x gram (133.3333 x 750 = 99999.975, BUKAN
-- 100000). Test ini mengunci properti itu: siapa pun yang nanti
-- "menyederhanakan" penulisan kas supaya dihitung ulang dari harga per gram
-- akan membuat test ini merah karena selisih pembulatan 2,5 sen akan bocor
-- ke ledger kas.
select is(
  (select jumlah from public.kas_gerakan
   where wadah_id = 603 and ref_tabel = 'bahan' and ref_id = :lot_id2),
  -100000::numeric,
  'kas berkurang persis 100000, bukan hasil kali ulang harga_satuan x gram'
);

select * from finish();
rollback;
