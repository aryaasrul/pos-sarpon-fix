begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(50);

select has_function('public', 'buat_transaksi', 'buat_transaksi() ada');

-- ---------------------------------------------------------------------------
-- Fixture
-- ---------------------------------------------------------------------------
select tes_buat_pengguna('33333333-3333-3333-3333-333333333333', 'owner', 'owner');

insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (602, 'Laci', 'tunai');

insert into public.bahan (id, nama, jenis, satuan, lacak_stok, varian_id) overriding system value values
  (930, 'Gayo Lot Juni',     'bean',     'gram', true, tes_varian()),
  (931, 'Cup + lid',         'non_bean', 'pcs',  false, null),
  (932, 'Sirup Gula',        'non_bean', 'ml',   true, null),
  (933, 'Bean Tanpa Harga',  'bean',     'gram', true, tes_varian());
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (930,  145.0000, current_date - 30),
  (931, 1200.0000, current_date - 30),
  (932,   20.0000, current_date - 30);
-- bahan 933 sengaja TIDAK diberi harga: HPP-nya harus NULL (tak diketahui).
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values
  (930, 'beli', 1000),
  (932, 'beli', 1000),
  (933, 'beli',  500);

-- V60: 15 g bean + 1 cup. HPP = 15 × 145 + 1200 = 3375.
--      harga = ceil(3375 × 1,3 / 1000) × 1000 = 5000.
insert into public.produk (id, nama, kategori, margin, pembulatan) overriding system value
  values (820, 'V60', 'manual brew', 0.30, 1000);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (720, 820, 1, current_date - 30);
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (720, 'bean',  null, 15),
  (720, 'tetap', 931,  1);
select tes_daftarkan_bean();

-- Kopi Susu: 10 g bean + 5 ml sirup (dua-duanya dilacak).
--      HPP = 10 × 145 + 5 × 20 = 1550. harga = ceil(1550 × 1,3 / 1000) × 1000 = 3000.
insert into public.produk (id, nama, kategori, margin, pembulatan) overriding system value
  values (821, 'Kopi Susu', 'signature', 0.30, 1000);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (721, 821, 1, current_date - 30);
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (721, 'bean',  null, 10),
  (721, 'tetap', 932,  5);
select tes_daftarkan_bean();

-- Buku: harga_mode 'tetap', resepnya satu baris 'tetap' ke barang terlacak,
-- dan sama sekali tidak punya slot bean.
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (934, 'Filosofi Kopi', 'barang', 'pcs', true);
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (934, 30000.0000, current_date - 30);
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (934, 'beli', 10);
insert into public.produk (id, nama, kategori, harga_mode, harga_tetap)
  overriding system value
  values (823, 'Buku Filosofi Kopi', 'buku', 'tetap', 45000);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (723, 823, 1, current_date - 30);
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (723, 'tetap', 934, 1);

-- Produk yang belum punya resep sama sekali.
insert into public.produk (id, nama, kategori) overriding system value
  values (822, 'Produk Tanpa Resep', 'lain');

-- Produk untuk menguji rollback penjualan separuh. Bahan 935 HANYA dipakai
-- oleh produk 824 dan produk 824 hanya dipakai oleh penjualan yang sengaja
-- digagalkan, jadi ada/tidaknya baris stok untuk 935 adalah bukti langsung
-- apakah gerakan stok baris pertama ikut dibatalkan.
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (935, 'Bahan Uji Rollback', 'non_bean', 'pcs', true);
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (935, 2000.0000, current_date - 30);
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (935, 'beli', 100);
insert into public.produk (id, nama, kategori, margin, pembulatan) overriding system value
  values (824, 'Uji Rollback', 'lain', 0.30, 1000);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (724, 824, 1, current_date - 30);
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (724, 'tetap', 935, 1);

-- Fixture untuk validasi slot bean. Ketiganya adalah kandidat bahan_bean_id
-- yang HARUS ditolak, dan masing-masing sengaja hanya melanggar SATU syarat.
--
-- Penjagaan di buat_transaksi() berbunyi:
--   if not found or v_bean_row.jenis <> 'bean' or not v_bean_row.aktif
-- -- tiga klausa dalam satu kondisi. Kalau satu baris umpan melanggar dua
-- klausa sekaligus, klausa yang satunya tidak punya mutasi pembunuh: menghapus
-- klausa itu dari migration tidak membuat satu assertion pun merah, karena
-- klausa tetangganya masih menangkap baris yang sama. Itu BUKAN teori --
-- dijalankan sungguhan: dulu 940 'Air' sekaligus non_bean DAN aktif = false,
-- dan menghapus `v_bean_row.jenis <> 'bean'` dari migration membuat seluruh
-- suite tetap hijau (0 assertion merah dari 237). Cek "apakah ia bean" -- inti
-- dari seluruh penjagaan ini -- praktis tidak diuji.
--
-- Karena itu tiap umpan dipetakan satu-lawan-satu ke satu klausa:
--   940 'Air'        : satu-satunya cacatnya JENIS -- non_bean, tapi AKTIF dan
--                      BERSTOK, jadi ia lolos dua klausa lain dan hanya bisa
--                      ditolak oleh `jenis <> 'bean'`. Murah (Rp 1/ml), persis
--                      seperti bahan yang dipakai eksploit nyata untuk menjual
--                      V60 seharga 1000 alih-alih 5000. (Baris eksploit aslinya
--                      kebetulan juga nonaktif; sisi "nonaktif"-nya diuji
--                      tersendiri oleh 942, jadi di sini sengaja dibuat aktif.)
--   941 'Lot Habis'  : bean sah dan AKTIF, satu-satunya cacatnya STOK = 0
--                      (tidak pernah ada baris stok_gerakan masuk) -- lot yang
--                      tidak pernah muncul di v_harga_produk;
--   942 'Lot Pensiun': bean sah dan BERSTOK, satu-satunya cacatnya aktif=false.
-- Klausa keempat, `not found`, diuji dengan id 999999 yang memang tidak ada.
insert into public.bahan (id, nama, jenis, satuan, lacak_stok, aktif, varian_id)
  overriding system value values
  (940, 'Air',         'non_bean', 'ml',   true,  true, null),
  (941, 'Lot Habis',   'bean',     'gram', true,  true, tes_varian()),
  (942, 'Lot Pensiun', 'bean',     'gram', true,  false, tes_varian());
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (940,   1.0000, current_date - 30),
  (941, 150.0000, current_date - 30),
  (942, 150.0000, current_date - 30);
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values
  (940, 'beli', 500),
  (942, 'beli', 500);
-- 941 sengaja tanpa gerakan stok sama sekali.

-- Kasir yang sudah dinonaktifkan. public.pengguna tidak pernah dihapus (tidak
-- ada grant DELETE), jadi aktif = false ADALAH mekanisme offboarding-nya.
select tes_buat_pengguna('99999999-9999-9999-9999-999999999999', 'kasirmati', 'kasir');
update public.pengguna set aktif = false
 where id = '99999999-9999-9999-9999-999999999999';

insert into public.shift (dibuka_oleh, kas_awal)
  values ('33333333-3333-3333-3333-333333333333', 0);

-- ---------------------------------------------------------------------------
-- Hak akses: buat_transaksi() adalah SECURITY DEFINER yang menembus RLS, jadi
-- anon sama sekali tidak boleh bisa memanggilnya.
--
-- Hak akses diperiksa langsung ke katalog, BUKAN lewat throws_ok atas
-- pemanggilan sebagai anon. tes_jadi_anon() tidak memasang klaim 'sub', jadi
-- auth.uid() NULL dan badan function akan raise 'Harus login' dengan errcode
-- 42501 — persis errcode yang dilempar PostgreSQL saat EXECUTE ditolak. Test
-- semacam itu lolos baik revoke-nya ada maupun tidak: ia tidak membuktikan
-- apa-apa soal grant.
-- ---------------------------------------------------------------------------
select ok(
  not has_function_privilege('anon',
        'public.buat_transaksi(jsonb,bigint,uuid,text)', 'execute'),
  'anon tidak punya EXECUTE di buat_transaksi()'
);

-- Role authenticated tanpa klaim sub (tidak ada auth.uid()) juga ditolak.
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":930,"qty":1}]'::jsonb, 602) $$,
  '42501', null, 'pemanggil tanpa auth.uid() ditolak'
);
reset role;

-- ---------------------------------------------------------------------------
-- Penjualan A: satu baris, qty 2.
-- ---------------------------------------------------------------------------
select tes_jadi('33333333-3333-3333-3333-333333333333');

select lives_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":930,"qty":2}]'::jsonb, 602) $$,
  'transaksi berhasil dibuat'
);

reset role;

-- INTI: satu penjualan = TEPAT SATU baris stok_gerakan per bahan yang dilacak.
-- Test ini yang mengunci bug potong-dobel agar tidak bisa lahir kembali.
select is(
  (select count(*) from public.stok_gerakan
   where bahan_id = 930 and jenis = 'jual')::int,
  1,
  'satu penjualan menghasilkan tepat satu baris stok_gerakan jual'
);

select is(
  (select jumlah from public.stok_gerakan where bahan_id = 930 and jenis = 'jual'),
  -30::numeric,
  'gram terpotong = 15 × 2 = 30, bukan 60'
);

-- Bahan dengan lacak_stok = false tidak boleh menghasilkan gerakan stok apa pun.
select is_empty(
  $$ select 1 from public.stok_gerakan where bahan_id = 931 $$,
  'bahan dengan lacak_stok = false tidak menghasilkan baris stok_gerakan'
);

-- Uang masuk ke wadah. 5000 × 2 = 10000.
-- (Draf brief menulis 12000; angka itu terbawa dari fixture Task 8 yang
--  resepnya masih memakai kertas filter 500/pcs sehingga HPP-nya 3875 dan
--  harga jualnya 6000. Fixture di sini hanya bean + cup, jadi HPP = 3375 dan
--  harga jual = 5000.)
select is(
  (select saldo from public.v_saldo_kas where id = 602),
  10000::numeric,
  'kas bertambah sebesar total transaksi'
);

select is(
  (select count(*) from public.kas_gerakan
   where ref_tabel = 'transaksi' and kategori_kode = 'penjualan')::int,
  1,
  'satu penjualan menghasilkan tepat satu baris kas_gerakan penjualan'
);

select is(
  (select total from public.transaksi where id = (select min(id) from public.transaksi)),
  10000::numeric,
  'total header = jumlah total seluruh baris'
);

-- Harga dan HPP dihitung di server, bukan diterima dari client.
select results_eq(
  $$ select qty, harga_satuan, hpp_satuan, total
       from public.transaksi_item
      where transaksi_id = (select min(id) from public.transaksi) $$,
  $$ values (2, 5000::numeric, 3375::numeric, 10000::numeric) $$,
  'harga dan HPP baris dihitung di dalam function'
);

-- ---------------------------------------------------------------------------
-- Idempotency: client_request_id yang sama dua kali.
-- ---------------------------------------------------------------------------
select tes_jadi('33333333-3333-3333-3333-333333333333');

select lives_ok(
  $$ select public.buat_transaksi('[{"produk_id":820,"bahan_bean_id":930,"qty":1}]'::jsonb,
                                  602, '44444444-4444-4444-4444-444444444444') $$,
  'panggilan pertama dengan client_request_id berhasil'
);
select lives_ok(
  $$ select public.buat_transaksi('[{"produk_id":820,"bahan_bean_id":930,"qty":1}]'::jsonb,
                                  602, '44444444-4444-4444-4444-444444444444') $$,
  'panggilan ulang mengembalikan transaksi lama, bukan error'
);

reset role;

select is(
  (select count(*) from public.transaksi
   where client_request_id = '44444444-4444-4444-4444-444444444444')::int,
  1,
  'client_request_id yang sama dua kali hanya menghasilkan satu transaksi'
);

-- Panggilan ulang juga tidak boleh memotong stok atau menambah kas untuk
-- kedua kalinya — inilah bentuk lain dari bug potong-dobel.
select is(
  (select count(*) from public.stok_gerakan
   where bahan_id = 930 and jenis = 'jual')::int,
  2,
  'panggilan ulang tidak menambah baris stok_gerakan'
);

select is(
  (select saldo from public.v_saldo_kas where id = 602),
  15000::numeric,
  'panggilan ulang tidak menambah kas untuk kedua kalinya'
);

-- Kunci idempotency menandai REQUEST, bukan isi keranjang. Panggilan ulang
-- dengan kunci sama tapi keranjang berbeda mengembalikan struk yang lama dan
-- TIDAK menjual keranjang baru itu. Ini trade-off yang dipilih sadar (lihat
-- komentar di migration); di-test di sini supaya tidak berubah diam-diam.
select tes_jadi('33333333-3333-3333-3333-333333333333');

select is(
  (select (public.buat_transaksi('[{"produk_id":821,"bahan_bean_id":930,"qty":5}]'::jsonb,
                                 602,
                                 '44444444-4444-4444-4444-444444444444') ->> 'id')::bigint),
  (select id from public.transaksi
   where client_request_id = '44444444-4444-4444-4444-444444444444'),
  'kunci sama dengan keranjang berbeda mengembalikan struk yang asli'
);

reset role;

select is(
  (select count(*) from public.transaksi
   where client_request_id = '44444444-4444-4444-4444-444444444444')::int,
  1,
  'keranjang berbeda dengan kunci yang sama tidak membuat transaksi kedua'
);

select is(
  (select count(*) from public.stok_gerakan
   where bahan_id = 930 and jenis = 'jual')::int,
  2,
  'keranjang berbeda dengan kunci yang sama tidak memotong stok lagi'
);

-- ---------------------------------------------------------------------------
-- Penjualan C: dua baris, salah satunya qty 3, dua bahan terlacak.
-- 820 × 1 = 5000; 821 × 3 = 9000; total 14000.
-- ---------------------------------------------------------------------------
select tes_jadi('33333333-3333-3333-3333-333333333333');

select lives_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":930,"qty":1},
         {"produk_id":821,"bahan_bean_id":930,"qty":3}]'::jsonb,
       602, '55555555-5555-5555-5555-555555555555') $$,
  'transaksi multi-baris berhasil dibuat'
);

reset role;

select results_eq(
  $$ select sg.bahan_id, sg.jumlah
       from public.stok_gerakan sg
       join public.transaksi_item ti
         on ti.id = sg.ref_id and sg.ref_tabel = 'transaksi_item'
      where ti.transaksi_id = (select id from public.transaksi
                               where client_request_id
                                     = '55555555-5555-5555-5555-555555555555')
      order by sg.bahan_id, sg.jumlah $$,
  $$ values (930::bigint, -30::numeric),
            (930::bigint, -15::numeric),
            (932::bigint, -15::numeric) $$,
  'satu baris stok per (baris penjualan × bahan terlacak), besaran = jumlah resep × qty'
);

select is(
  (select total from public.transaksi
   where client_request_id = '55555555-5555-5555-5555-555555555555'),
  14000::numeric,
  'total transaksi multi-baris = 5000 + 3 × 3000'
);

-- ---------------------------------------------------------------------------
-- Penjualan D: client mengirim harga dan HPP palsu; keduanya harus diabaikan.
-- ---------------------------------------------------------------------------
select tes_jadi('33333333-3333-3333-3333-333333333333');

select lives_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":930,"qty":1,
          "harga_satuan":1,"hpp_satuan":999999,"total":1}]'::jsonb,
       602, '11111111-1111-1111-1111-111111111111') $$,
  'transaksi dengan harga kiriman client tetap berhasil'
);

reset role;

select results_eq(
  $$ select harga_satuan, hpp_satuan
       from public.transaksi_item
      where transaksi_id = (select id from public.transaksi
                            where client_request_id
                                  = '11111111-1111-1111-1111-111111111111') $$,
  $$ values (5000::numeric, 3375::numeric) $$,
  'harga/HPP kiriman client diabaikan, dipakai hasil hitungan server'
);

-- ---------------------------------------------------------------------------
-- Penjualan E: keranjang campur — satu produk ber-bean dan satu buku yang
-- resepnya tidak punya slot bean sama sekali (harga_mode 'tetap').
-- 5000 + 45000 = 50000.
-- ---------------------------------------------------------------------------
select tes_jadi('33333333-3333-3333-3333-333333333333');

select lives_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":930,"qty":1},
         {"produk_id":823,"qty":1}]'::jsonb,
       602, '22222222-2222-2222-2222-222222222222') $$,
  'keranjang campur produk ber-bean dan buku berhasil'
);

reset role;

-- bean_snapshot baris buku harus NULL, bukan terbawa dari baris sebelumnya.
select results_eq(
  $$ select produk_id, nama_snapshot, bean_snapshot, harga_satuan, hpp_satuan
       from public.transaksi_item
      where transaksi_id = (select id from public.transaksi
                            where client_request_id
                                  = '22222222-2222-2222-2222-222222222222')
      order by produk_id $$,
  $$ values (820::bigint, 'V60'::text, 'Gayo Lot Juni'::text,
             5000::numeric, 3375::numeric),
            (823::bigint, 'Buku Filosofi Kopi'::text, null::text,
             45000::numeric, 30000::numeric) $$,
  'snapshot per baris benar; bean_snapshot tidak bocor ke baris tanpa bean'
);

select results_eq(
  $$ select sg.bahan_id, sg.jumlah
       from public.stok_gerakan sg
       join public.transaksi_item ti
         on ti.id = sg.ref_id and sg.ref_tabel = 'transaksi_item'
      where ti.transaksi_id = (select id from public.transaksi
                               where client_request_id
                                     = '22222222-2222-2222-2222-222222222222')
      order by sg.bahan_id $$,
  $$ values (930::bigint, -15::numeric), (934::bigint, -1::numeric) $$,
  'buku memotong stok barangnya sendiri, bean tidak dipotong dua kali'
);

select is(
  (select total from public.transaksi
   where client_request_id = '22222222-2222-2222-2222-222222222222'),
  50000::numeric,
  'total keranjang campur = 5000 + 45000 (harga_tetap dipakai apa adanya)'
);

-- Invariant: seluruh uang yang masuk ke laci = jumlah seluruh header transaksi.
select is(
  (select saldo from public.v_saldo_kas where id = 602),
  (select sum(total) from public.transaksi),
  'saldo kas = jumlah total seluruh transaksi'
);

-- ---------------------------------------------------------------------------
-- Mode gagal: semuanya harus gagal keras, tanpa meninggalkan transaksi separuh.
-- ---------------------------------------------------------------------------
select tes_jadi('33333333-3333-3333-3333-333333333333');

select throws_ok(
  $$ select public.buat_transaksi('[]'::jsonb, 602) $$,
  '22023', null, 'p_items kosong ditolak'
);

select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":9999,"bahan_bean_id":930,"qty":1}]'::jsonb, 602) $$,
  'P0003', null, 'produk yang tidak ada ditolak'
);

-- Produk tanpa resep aktif: tanpa penjagaan, hitung_hpp() akan mengembalikan 0
-- (bukan NULL) sehingga penjualan tercatat seharga 0 tanpa potongan stok.
select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":822,"qty":1}]'::jsonb,
       602, '66666666-6666-6666-6666-666666666666') $$,
  'P0002', null, 'produk tanpa resep aktif ditolak'
);

select is_empty(
  $$ select 1 from public.transaksi
      where client_request_id = '66666666-6666-6666-6666-666666666666' $$,
  'panggilan yang gagal tidak meninggalkan header transaksi'
);

-- Penjualan multi-baris yang gagal di TENGAH jalan: baris pertama (produk 824)
-- sudah menulis transaksi_item DAN gerakan stoknya, baru baris kedua (produk
-- 822, tanpa resep) meledak. Seluruh penjualan harus lenyap — termasuk gerakan
-- stok baris pertama yang sudah terlanjur ditulis.
select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":824,"qty":1},{"produk_id":822,"qty":1}]'::jsonb,
       602, '88888888-8888-8888-8888-888888888888') $$,
  'P0002', null, 'penjualan gugur kalau salah satu barisnya gagal'
);

-- Lot bean yang belum punya harga: hitung_hpp() NULL -> hpp_satuan not null
-- gagal. Biaya yang tidak diketahui tidak boleh diam-diam dianggap nol.
select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":933,"qty":1}]'::jsonb,
       602, '77777777-7777-7777-7777-777777777777') $$,
  '23502', null, 'lot bean tanpa harga ditolak, bukan dianggap gratis'
);

reset role;

select is_empty(
  $$ select 1 from public.stok_gerakan where bahan_id = 933 and jenis = 'jual' $$,
  'penjualan yang gagal tidak memotong stok sama sekali'
);

select is_empty(
  $$ select 1 from public.stok_gerakan where bahan_id = 935 and jenis = 'jual' $$,
  'gerakan stok baris pertama ikut dibatalkan saat baris kedua gagal'
);

select is_empty(
  $$ select 1 from public.transaksi_item where produk_id = 824 $$,
  'baris penjualan pertama ikut dibatalkan saat baris kedua gagal'
);

-- ---------------------------------------------------------------------------
-- Validasi slot bean.
--
-- Sebelum penjagaan ini ada, satu-satunya batasan atas bahan_bean_id adalah FK
-- ke bahan(id). Eksploitnya dijalankan sungguhan -- dan dijalankan ULANG atas
-- fixture di file ini, dengan blok validasi dicopot dari migration, supaya
-- angkanya bukan angka kenangan: V60 (slot 15 g bean, lot sah Rp 145/g)
-- dijual dengan bahan_bean_id = 940 'Air' (Rp 1/ml) -- BERHASIL dengan total
-- 2000 alih-alih 5000, bean_snapshot tertulis 'Air', dan stok 940 terdorong ke
-- -15 g. Dengan bahan_bean_id = 942 (lot bean yang sudah dipensiunkan) juga
-- BERHASIL, bean_snapshot 'Lot Pensiun'. bahan dan bahan_harga dua-duanya
-- `for select using (true)` untuk authenticated, jadi tiap kasir bisa membaca
-- semua harga dan memilih yang termurah.
--
-- Keempat penolakan di bawah memetakan satu-lawan-satu ke empat klausa
-- penjagaan (jenis, aktif, not found, stok) -- lihat catatan di blok fixture
-- soal kenapa pemetaan itu wajib satu-lawan-satu.
-- ---------------------------------------------------------------------------
select tes_jadi('33333333-3333-3333-3333-333333333333');

-- Klausa `v_bean_row.jenis <> 'bean'`. 940 AKTIF dan BERSTOK, jadi ini
-- satu-satunya klausa yang bisa menolaknya: hapus klausa itu dari migration
-- dan penjualan ini BERHASIL -- assertion ini, lalu dua assertion is_empty di
-- bawah, berubah merah.
select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":940,"qty":1}]'::jsonb,
       602, 'aaaa0001-0000-0000-0000-000000000001') $$,
  'P0016', null, 'bahan non_bean sebagai lot bean ditolak'
);

select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":942,"qty":1}]'::jsonb,
       602, 'aaaa0002-0000-0000-0000-000000000002') $$,
  'P0016', null, 'lot bean yang sudah dinonaktifkan ditolak'
);

-- bahan_bean_id yang sama sekali tidak ada: dulu baru meledak sebagai 23503
-- dari FK transaksi_item, setelah header dan sebagian barisnya ditulis.
select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":999999,"qty":1}]'::jsonb,
       602, 'aaaa0003-0000-0000-0000-000000000003') $$,
  'P0016', null, 'bahan_bean_id yang tidak ada di tabel bahan ditolak'
);

-- Resep berslot bean tapi client tidak memilih lot. Dulu "kebetulan" ditolak
-- oleh hpp_satuan not null (23502) dengan pesan yang tidak menjelaskan apa-apa.
--
-- PESANNYA ikut dicocokkan, bukan cuma errcode-nya, dan itu yang membuat
-- assertion ini punya mutasi pembunuh sendiri. Menghapus cek `v_bean is null`
-- saja tidak akan membuat errcode berubah: lookup di bawahnya tetap `not
-- found` untuk v_bean NULL dan tetap melempar P0016. Yang hilang justru satu-
-- satunya hal yang berharga dari cek itu -- pesan yang memberi tahu kasir apa
-- yang harus ia lakukan, alih-alih "Bahan  bukan lot bean yang aktif" dengan
-- id yang kosong.
select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"qty":1}]'::jsonb,
       602, 'aaaa0004-0000-0000-0000-000000000004') $$,
  'P0016', 'Produk 820 (V60) memerlukan pilihan lot bean',
  'produk berslot bean tanpa bahan_bean_id ditolak dengan pesan jelas'
);

-- Lot bean sah dan aktif tapi stoknya nol: ditolak, dengan errcode SENDIRI --
-- artinya beda dari "lot tidak sah", dan jalan keluarnya pun beda (pilih lot
-- lain / catat pembelian, bukan muat ulang menu).
select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":941,"qty":1}]'::jsonb,
       602, 'aaaa0005-0000-0000-0000-000000000005') $$,
  'P0018', null, 'lot bean yang stoknya habis ditolak'
);

reset role;

-- Inti dari eksploit: tanpa validasi, penolakan-penolakan di atas justru
-- BERHASIL dan memotong stok bahan yang salah sampai negatif.
select is_empty(
  $$ select 1 from public.stok_gerakan
      where bahan_id in (940, 941, 942) and jenis = 'jual' $$,
  'tidak satu pun lot bean tak sah terpotong stoknya'
);

select is_empty(
  $$ select 1 from public.transaksi
      where client_request_id in ('aaaa0001-0000-0000-0000-000000000001',
                                  'aaaa0002-0000-0000-0000-000000000002',
                                  'aaaa0003-0000-0000-0000-000000000003',
                                  'aaaa0004-0000-0000-0000-000000000004',
                                  'aaaa0005-0000-0000-0000-000000000005') $$,
  'penolakan slot bean tidak meninggalkan header transaksi'
);

-- Resep-lah yang berwenang, bukan client: produk tanpa slot bean yang dikirimi
-- bahan_bean_id tidak boleh menyimpan snapshot bean yang tidak ada di resepnya.
select tes_jadi('33333333-3333-3333-3333-333333333333');
select lives_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":823,"bahan_bean_id":930,"qty":1}]'::jsonb,
       602, 'aaaa0006-0000-0000-0000-000000000006') $$,
  'produk tanpa slot bean tetap terjual walau client mengirim bahan_bean_id'
);
reset role;

select results_eq(
  $$ select bahan_bean_id, bean_snapshot from public.transaksi_item
      where transaksi_id = (select id from public.transaksi
                            where client_request_id
                                  = 'aaaa0006-0000-0000-0000-000000000006') $$,
  $$ values (null::bigint, null::text) $$,
  'bahan_bean_id kiriman client diabaikan untuk produk tanpa slot bean'
);

-- ---------------------------------------------------------------------------
-- Pengguna yang dinonaktifkan tidak boleh menulis penjualan.
--
-- Penjagaan lama hanya memeriksa auth.uid() is null, jadi ia lolos: kasir
-- nonaktif benar-benar mendapat nomor struk, potongan stok, dan baris kas --
-- sementara catat_opname() pada pengguna yang SAMA menolaknya. Karena
-- public.pengguna tidak punya grant DELETE, aktif = false adalah satu-satunya
-- cara memberhentikan orang, dan jalur tulis paling bernilai justru yang
-- mengabaikannya.
-- ---------------------------------------------------------------------------
select tes_jadi('99999999-9999-9999-9999-999999999999');
select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":930,"qty":1}]'::jsonb,
       602, 'bbbb0001-0000-0000-0000-000000000001') $$,
  '42501', null, 'pengguna yang dinonaktifkan ditolak buat_transaksi()'
);
reset role;

select is_empty(
  $$ select 1 from public.transaksi
      where client_request_id = 'bbbb0001-0000-0000-0000-000000000001' $$,
  'penjualan oleh pengguna nonaktif tidak meninggalkan apa pun'
);

-- ---------------------------------------------------------------------------
-- Shift wajib terbuka.
-- ---------------------------------------------------------------------------
update public.shift
   set ditutup_pada = now(), ditutup_oleh = '33333333-3333-3333-3333-333333333333'
 where ditutup_pada is null;

select tes_jadi('33333333-3333-3333-3333-333333333333');

select throws_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":930,"qty":1}]'::jsonb, 602) $$,
  'P0002', null, 'penjualan tanpa shift terbuka ditolak'
);

reset role;

select * from finish();
rollback;
