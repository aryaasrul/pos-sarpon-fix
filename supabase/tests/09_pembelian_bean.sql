begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(12);

select has_function('public', 'catat_pembelian_bean', 'catat_pembelian_bean() ada');

-- ---------------------------------------------------------------------------
-- Fixture
-- ---------------------------------------------------------------------------
select tes_buat_pengguna('55555555-5555-5555-5555-555555555555', 'owner', 'owner');
select tes_buat_pengguna('66666666-6666-6666-6666-666666666666', 'kasir', 'kasir');
insert into public.shift (dibuka_oleh) values ('55555555-5555-5555-5555-555555555555');
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (603, 'Laci', 'tunai');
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
        'public.catat_pembelian_bean(text,text,text,date,numeric,numeric,bigint,text)',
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
  $$ select public.catat_pembelian_bean('X', 'Y', 'natural', current_date, 100, 10000, 603) $$,
  '42501', null, 'pemanggil tanpa auth.uid() ditolak'
);
reset role;

-- Kasir bukan owner: harus ditolak.
select tes_jadi('66666666-6666-6666-6666-666666666666');
select throws_ok(
  $$ select public.catat_pembelian_bean('X', 'Y', 'natural', current_date, 100, 10000, 603) $$,
  '42501', null, 'kasir ditolak, hanya owner yang boleh mencatat pembelian'
);
reset role;

-- Gram nol/negatif ditolak, dan tidak meninggalkan bahan setengah tercatat.
select tes_jadi('55555555-5555-5555-5555-555555555555');
select throws_ok(
  $$ select public.catat_pembelian_bean('Lot Gagal', 'Y', 'natural', current_date, 0, 10000, 603) $$,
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
                                        current_date, 500, 50000, 999999) $$,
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
                                   current_date - 7, 1000, 145000, 603, 'Gayo')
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

select * from finish();
rollback;
