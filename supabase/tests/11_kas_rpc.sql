begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(38);

select has_function('public', 'catat_kas', 'catat_kas() ada');
select has_function('public', 'transfer_kas', 'transfer_kas() ada');
select has_function('public', 'tutup_kasir_harian', 'tutup_kasir_harian() ada');
-- K-3.1: signature TANPA p_tanggal. Killing mutation: siapa pun menambah
-- kembali argumen tanggal (inilah yang membuka ulang bug §3.1) -> has_function
-- dengan tepat 3 arg {bigint,numeric,text} menjadi false -> test merah.
select has_function('public', 'tutup_kasir_harian', ARRAY['bigint', 'numeric', 'text'],
  'tutup_kasir_harian signature 3-arg tanpa p_tanggal (backdate mustahil struktural)');

-- ---------------------------------------------------------------------------
-- Hak akses: ketiga RPC SECURITY DEFINER menembus RLS, jadi anon sama sekali
-- tidak boleh bisa memanggilnya. Diperiksa langsung ke katalog, BUKAN lewat
-- pemanggilan sebagai anon -- badan function juga menolak pemanggil tanpa
-- identitas dengan errcode-nya sendiri, jadi test lewat pemanggilan akan
-- lolos baik revoke-nya ada maupun tidak.
-- ---------------------------------------------------------------------------
select ok(
  not has_function_privilege('anon', 'public.catat_kas(bigint,text,numeric,text)', 'execute'),
  'anon tidak punya EXECUTE di catat_kas()'
);
select ok(
  not has_function_privilege('anon',
        'public.transfer_kas(bigint,bigint,numeric,text)', 'execute'),
  'anon tidak punya EXECUTE di transfer_kas()'
);
select ok(
  not has_function_privilege('anon',
        'public.tutup_kasir_harian(bigint,numeric,text)', 'execute'),
  'anon tidak punya EXECUTE di tutup_kasir_harian()'
);

select tes_buat_pengguna('77777777-7777-7777-7777-777777777777', 'owner', 'owner');
select tes_buat_pengguna('88888888-8888-8888-8888-888888888888', 'kasir1', 'kasir');
insert into public.shift (dibuka_oleh) values ('77777777-7777-7777-7777-777777777777');
insert into public.kas_wadah (id, nama, jenis) overriding system value values
  (604, 'Laci', 'tunai'),
  (605, 'BCA',  'bank');
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah)
  values (604, 'saldo_awal', 1000000);

select tes_jadi('77777777-7777-7777-7777-777777777777');
select public.transfer_kas(604, 605, 400000, 'setor ke bank');
-- reset role WAJIB sebelum membaca v_saldo_kas: grant SELECT-nya sudah
-- dicabut dari authenticated (lihat 20260912154519_kunci_hak_akses.sql --
-- view itu security_invoker, jadi untuk kasir ia akan menjawab dengan saldo
-- yang salah alih-alih menolak). Pembacaan verifikasi di test dilakukan
-- sebagai postgres.
reset role;

select is( (select saldo from public.v_saldo_kas where id = 604), 600000::numeric,
           'wadah asal berkurang' );
select is( (select saldo from public.v_saldo_kas where id = 605), 400000::numeric,
           'wadah tujuan bertambah' );
select tes_jadi('77777777-7777-7777-7777-777777777777');
select is( (select count(*) from public.kas_gerakan
            where kategori_kode = 'transfer' and pasangan_id is not null)::int,
           1, 'kedua baris transfer saling menunjuk lewat pasangan_id' );

-- tutup kasir: fisik 595.000, sistem 600.000 → selisih −5.000
select public.tutup_kasir_harian(604, 595000, 'kurang 5rb');
reset role;

select is( (select selisih from public.tutup_kasir where wadah_id = 604),
           -5000::numeric, 'selisih tercatat −5000' );

select is( (select saldo from public.v_saldo_kas where id = 604), 595000::numeric,
           'setelah tutup, saldo sistem sama dengan hasil hitung fisik' );

-- tutup_kasir_harian() dipanggil di atas SEBAGAI authenticated, sesudah grant
-- SELECT v_saldo_kas dicabut dari role itu. Ia tetap membaca saldo PENUH
-- (600.000) karena SECURITY DEFINER berjalan sebagai pemilik view -- grant
-- authenticated tidak menyentuhnya. Inilah yang membuat pencabutan grant itu
-- aman: satu-satunya pemakai sah view tidak bergantung padanya.
select is( (select saldo_sistem from public.tutup_kasir where wadah_id = 604),
           600000::numeric,
           'tutup_kasir_harian tetap membaca saldo penuh walau grant view dicabut' );

-- Baris koreksi uang harus bisa dijoin balik ke penutupan yang melahirkannya.
select is(
  (select g.ref_id from public.kas_gerakan g
    where g.wadah_id = 604 and g.kategori_kode = 'selisih_kas'),
  (select t.id from public.tutup_kasir t where t.wadah_id = 604),
  'baris selisih_kas menunjuk balik ke baris tutup_kasir lewat ref_id'
);

-- ---------------------------------------------------------------------------
-- tutup_kasir_harian: arah selisih SEBALIKNYA -- fisik LEBIH BANYAK dari
-- saldo sistem. Kasus di atas (fisik < sistem) hanya membuktikan arah turun;
-- v_selisih := p_saldo_fisik - v_sistem dievaluasi identik untuk kedua arah,
-- tapi kalau seseorang nanti menulis ulang jadi dua cabang (if/else) dengan
-- tanda yang salah hanya di satu cabang, hanya test yang menembak arah itu
-- yang akan menangkapnya -- karena itu arah naik diuji terpisah, dengan
-- wadah & tanggal berbeda supaya tidak bentrok dengan unique (tanggal, wadah_id)
-- pada penutupan 604 di atas.
-- ---------------------------------------------------------------------------
insert into public.kas_wadah (id, nama, jenis) overriding system value values
  (606, 'GoPay', 'ewallet');
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah)
  values (606, 'saldo_awal', 100000);

select tes_jadi('77777777-7777-7777-7777-777777777777');
select public.tutup_kasir_harian(606, 130000, 'lebih 30rb') as selisih_606 \gset
reset role;

select is( :selisih_606::numeric, 30000::numeric,
  'tutup_kasir_harian: fisik lebih banyak dari sistem -> mengembalikan selisih positif' );

select is(
  (select jumlah from public.kas_gerakan
   where wadah_id = 606 and kategori_kode = 'selisih_kas'),
  30000::numeric,
  'selisih positif tertulis sebagai baris selisih_kas bertanda +, bukan -' );

select is( (select saldo from public.v_saldo_kas where id = 606), 130000::numeric,
  'setelah tutup, saldo sistem wadah 606 sama dengan hasil hitung fisik (arah naik)' );

-- ---------------------------------------------------------------------------
-- catat_kas: arah ditentukan kategori, bukan oleh tanda yang dikirim caller.
-- ---------------------------------------------------------------------------
select tes_jadi('77777777-7777-7777-7777-777777777777');
select public.catat_kas(605, 'sewa', 50000, 'sewa bulan ini') as sewa_id \gset
reset role;

select is( (select jumlah from public.kas_gerakan where id = :sewa_id), -50000::numeric,
  'catat_kas kategori berarah keluar (sewa) menulis jumlah negatif walau p_jumlah positif' );

select tes_jadi('77777777-7777-7777-7777-777777777777');
select public.catat_kas(605, 'modal_masuk', 200000, 'modal tambahan') as modal_id \gset
reset role;

select is( (select jumlah from public.kas_gerakan where id = :modal_id), 200000::numeric,
  'catat_kas kategori berarah masuk (modal_masuk) menulis jumlah positif' );

select tes_jadi('77777777-7777-7777-7777-777777777777');
select throws_ok(
  $$ select public.catat_kas(605, 'kategori_ngarang', 1000, null) $$,
  'P0011', null, 'catat_kas menolak kategori yang tidak dikenal'
);
reset role;

select tes_jadi('77777777-7777-7777-7777-777777777777');
select throws_ok(
  $$ select public.catat_kas(605, 'transfer', 1000, null) $$,
  'P0012', null, 'catat_kas menolak kategori transfer, harus lewat transfer_kas()'
);
reset role;

select tes_jadi('77777777-7777-7777-7777-777777777777');
select throws_ok(
  $$ select public.catat_kas(605, 'sewa', 0, null) $$,
  'P0004', null, 'catat_kas menolak jumlah nol/negatif'
);
reset role;

-- Role authenticated tanpa klaim sub (auth.uid() NULL) HARUS ditolak juga --
-- ini yang membuktikan `is distinct from 'owner'` benar-benar diperlukan.
-- Untuk peran non-null manapun (mis. 'kasir'), `<> 'owner'` dan
-- `is distinct from 'owner'` berperilaku identik, jadi test kasir di bawah
-- TIDAK membuktikan null-safety-nya; hanya test tanpa sub ini yang bisa.
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select public.catat_kas(605, 'sewa', 1000, null) $$,
  '42501', null, 'catat_kas menolak pemanggil tanpa auth.uid() (bukan hanya bukan-owner)'
);
reset role;

select tes_jadi('88888888-8888-8888-8888-888888888888');
select throws_ok(
  $$ select public.catat_kas(605, 'sewa', 1000, null) $$,
  '42501', null, 'catat_kas menolak pemanggil yang bukan owner'
);
reset role;

-- ---------------------------------------------------------------------------
-- transfer_kas: guard tambahan di luar jalur bahagia yang sudah diuji di atas.
-- ---------------------------------------------------------------------------
select tes_jadi('77777777-7777-7777-7777-777777777777');
select throws_ok(
  $$ select public.transfer_kas(604, 604, 1000, null) $$,
  'P0009', null, 'transfer_kas menolak wadah asal sama dengan tujuan'
);
reset role;

select tes_jadi('77777777-7777-7777-7777-777777777777');
select throws_ok(
  $$ select public.transfer_kas(604, 605, 0, null) $$,
  'P0004', null, 'transfer_kas menolak jumlah nol/negatif'
);
reset role;

-- Sama seperti catat_kas() di atas: peran non-null manapun berperilaku sama
-- di bawah `<>` maupun `is distinct from`, jadi hanya pemanggil TANPA
-- auth.uid() sama sekali yang bisa membuktikan null-safety guard ini.
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select public.transfer_kas(604, 605, 1000, null) $$,
  '42501', null, 'transfer_kas menolak pemanggil tanpa auth.uid() (bukan hanya bukan-owner)'
);
reset role;

select tes_jadi('88888888-8888-8888-8888-888888888888');
select throws_ok(
  $$ select public.transfer_kas(604, 605, 1000, null) $$,
  '42501', null, 'transfer_kas menolak pemanggil yang bukan owner'
);
reset role;

-- ---------------------------------------------------------------------------
-- tutup_kasir_harian: wadah tak dikenal, pemanggil tanpa identitas, selisih
-- nol (tidak boleh menulis baris kas_gerakan karena check jumlah <> 0), dan
-- penutupan kedua pada tanggal+wadah yang sama (dilarang oleh unique index).
-- ---------------------------------------------------------------------------
select tes_jadi('77777777-7777-7777-7777-777777777777');
select throws_ok(
  $$ select public.tutup_kasir_harian(999999, 0, null) $$,
  'P0010', null, 'tutup_kasir_harian menolak wadah yang tidak ada'
);
reset role;

select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select public.tutup_kasir_harian(604, 0, null) $$,
  '42501', null, 'pemanggil tanpa auth.uid() ditolak oleh tutup_kasir_harian'
);
reset role;

-- Saldo sistem wadah 605 pada titik ini: 400000 (transfer masuk) − 50000
-- (sewa) + 200000 (modal_masuk) = 550000. Fisik dilaporkan sama →
-- selisih harus nol dan TIDAK ADA baris selisih_kas baru untuk wadah ini.
select tes_jadi('77777777-7777-7777-7777-777777777777');
select public.tutup_kasir_harian(605, 550000, 'pas') as selisih_605 \gset
reset role;

select is( :selisih_605::numeric, 0::numeric,
  'tutup_kasir_harian: fisik sama dengan sistem -> mengembalikan selisih nol' );

select is(
  (select count(*)::int from public.kas_gerakan
   where wadah_id = 605 and kategori_kode = 'selisih_kas'),
  0, 'selisih nol -> tidak ada baris selisih_kas yang ditulis' );

select tes_jadi('77777777-7777-7777-7777-777777777777');
select throws_ok(
  $$ select public.tutup_kasir_harian(605, 550000, 'lagi') $$,
  '23505', null, 'tutup_kasir_harian menolak penutupan kedua untuk tanggal+wadah yang sama'
);
reset role;

-- ---------------------------------------------------------------------------
-- K-3.1 (amandemen §3.1): tanggal diambil dari server dalam WIB, bukan dari
-- client. DB jalan di UTC; tanpa ini, tutup kasir antara 00:00-07:00 WIB
-- membawa tanggal client satu hari di depan UTC current_date dan ditolak.
-- p_tanggal dicabut dari signature -- backdate mustahil secara struktural
-- (tidak ada input tanggal), jadi penjaga P0017 pensiun. Tanggal dihitung
-- server-side: (now() AT TIME ZONE 'Asia/Jakarta')::date. now() konstan dalam
-- transaksi, jadi angka yang ditulis di baris-baris tutup di atas cocok tepat
-- dengan perhitungan WIB di sini. Killing mutation: ganti v_tanggal ->
-- current_date (UTC) -> test merah saat dijalankan 17:00-23:59 UTC; di luar
-- itu angkanya kebetulan sama, tapi perlindungan utamanya adalah struktural
-- (signature tanpa input tanggal), bukan test ini.
-- ---------------------------------------------------------------------------
select is(
  (select tanggal from public.tutup_kasir where wadah_id = 604),
  (now() at time zone 'Asia/Jakarta')::date,
  'tutup_kasir_harian menulis tanggal hari ini WIB (server-side), bukan UTC current_date'
);

-- ---------------------------------------------------------------------------
-- Wadah yang tidak ada: pesan yang bisa dibaca kasir, bukan 23503 mentah dari
-- foreign key. Artinya identik dengan penjagaan wadah di tutup_kasir_harian(),
-- jadi errcode-nya sengaja dipakai bersama (P0010).
-- ---------------------------------------------------------------------------
select tes_jadi('77777777-7777-7777-7777-777777777777');
select throws_ok(
  $$ select public.catat_kas(999999, 'sewa', 1000, null) $$,
  'P0010', null, 'catat_kas menolak wadah yang tidak ada dengan pesan sendiri'
);
select throws_ok(
  $$ select public.transfer_kas(999999, 605, 1000, null) $$,
  'P0010', null, 'transfer_kas menolak wadah asal yang tidak ada'
);
-- p_ke yang salah dulu baru meledak pada insert KEDUA, setelah baris keluar
-- ditulis -- di dalam transaksi yang sama sehingga tidak ada baris tertinggal,
-- tapi dengan pesan yang tidak menyebut wadah mana yang salah.
select throws_ok(
  $$ select public.transfer_kas(605, 999999, 1000, null) $$,
  'P0010', null, 'transfer_kas menolak wadah tujuan yang tidak ada'
);
reset role;

select is(
  (select count(*)::int from public.kas_gerakan
    where kategori_kode = 'transfer'),
  2,
  'transfer yang ditolak tidak meninggalkan baris kas_gerakan separuh'
);

select * from finish();
rollback;
