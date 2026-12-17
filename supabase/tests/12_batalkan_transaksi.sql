begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(19);

select has_function('public', 'batalkan_transaksi', 'batalkan_transaksi() ada');

-- ---------------------------------------------------------------------------
-- Hak akses: SECURITY DEFINER ini menembus RLS dan mengizinkan pembatalan
-- penjualan, jadi anon sama sekali tidak boleh bisa memanggilnya. Diperiksa
-- langsung ke katalog, BUKAN lewat pemanggilan sebagai anon -- badan function
-- juga menolak pemanggil tanpa identitas dengan errcode-nya sendiri, jadi
-- test lewat pemanggilan akan lolos baik revoke-nya ada maupun tidak.
-- ---------------------------------------------------------------------------
select ok(
  not has_function_privilege('anon', 'public.batalkan_transaksi(bigint,text)', 'execute'),
  'anon tidak punya EXECUTE di batalkan_transaksi()'
);

-- ---------------------------------------------------------------------------
-- Fixture: dua bahan terlacak (bean utama + barang tetap "cup") supaya satu
-- baris penjualan menulis DUA baris stok_gerakan, bukan satu -- ini yang
-- membuktikan pembalikan meniru baris demi baris, bukan agregat.
-- ---------------------------------------------------------------------------
select tes_buat_pengguna('88888888-8888-8888-8888-888888888888', 'owner', 'owner');
select tes_buat_pengguna('99999999-9999-9999-9999-999999999999', 'kasir1', 'kasir');
insert into public.shift (dibuka_oleh) values ('88888888-8888-8888-8888-888888888888');
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (606, 'Laci', 'tunai');
insert into public.bahan (id, nama, jenis, satuan, lacak_stok, varian_id) overriding system value
  values (950, 'Gayo Lot Juni', 'bean', 'gram', true, tes_varian()),
         (951, 'Cup 12oz', 'barang', 'pcs', true, null);
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (950, 145.0000, current_date - 30),
  (951, 500.0000, current_date - 30);
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values
  (950, 'beli', 1000),
  (951, 'beli', 500);
insert into public.produk (id, nama, kategori) overriding system value
  values (830, 'V60', 'manual brew');
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (730, 830, 1, current_date - 30);
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (730, 'bean', null, 15),
  (730, 'tetap', 951, 1);
select tes_daftarkan_bean();

select tes_jadi('88888888-8888-8888-8888-888888888888');
select (public.buat_transaksi('[{"produk_id":830,"bahan_bean_id":950,"qty":2}]'::jsonb,
        606) ->> 'id')::bigint as trx \gset
select (select total from public.transaksi where id = :trx) as total \gset
reset role;

-- ---------------------------------------------------------------------------
-- Jalur penolakan, semua diuji SEBELUM pembatalan sungguhan supaya tidak
-- ada efek samping pada baris yang dipakai test nilai balik di bawah.
-- ---------------------------------------------------------------------------
select tes_jadi('99999999-9999-9999-9999-999999999999');
select throws_ok(
  'select public.batalkan_transaksi(' || :trx || ', ''coba kasir'')',
  '42501', null, 'batalkan_transaksi menolak pemanggil yang bukan owner'
);
reset role;

-- Role authenticated tanpa klaim sub (auth.uid() NULL) HARUS ditolak juga --
-- ini yang membuktikan `is distinct from 'owner'` benar-benar diperlukan.
-- Untuk peran non-null manapun (mis. 'kasir' di atas), `<>` dan
-- `is distinct from` berperilaku identik, jadi test kasir TIDAK membuktikan
-- null-safety-nya; hanya test tanpa sub ini yang bisa.
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  'select public.batalkan_transaksi(' || :trx || ', ''coba tanpa identitas'')',
  '42501', null, 'batalkan_transaksi menolak pemanggil tanpa auth.uid() (bukan hanya bukan-owner)'
);
reset role;

select tes_jadi('88888888-8888-8888-8888-888888888888');
select throws_ok(
  'select public.batalkan_transaksi(' || :trx || ', ''   '')',
  'P0013', null, 'batalkan_transaksi menolak alasan kosong/spasi'
);
reset role;

select tes_jadi('88888888-8888-8888-8888-888888888888');
select throws_ok(
  $$ select public.batalkan_transaksi(999999, 'tidak ada') $$,
  'P0014', null, 'batalkan_transaksi menolak transaksi yang tidak ditemukan'
);
reset role;

-- ---------------------------------------------------------------------------
-- Pembatalan sungguhan.
-- ---------------------------------------------------------------------------
select tes_jadi('88888888-8888-8888-8888-888888888888');
select public.batalkan_transaksi(:trx, 'salah input');
reset role;

select isnt( (select dibatalkan_pada from public.transaksi where id = :trx), null,
             'transaksi ditandai batal, bukan dihapus' );
select is( (select count(*) from public.transaksi where id = :trx)::int, 1,
           'baris transaksi tetap ada' );
select is( (select count(*) from public.transaksi_item where transaksi_id = :trx)::int, 1,
           'baris transaksi_item tetap ada, tidak dihapus' );

-- Baris asli tetap utuh: dua baris 'jual' (bean + cup), tidak berkurang.
select is(
  (select count(*) from public.stok_gerakan
   where jenis = 'jual' and ref_tabel = 'transaksi_item'
     and ref_id in (select id from public.transaksi_item where transaksi_id = :trx))::int,
  2, 'kedua baris stok_gerakan jual asli tetap ada, tidak diubah'
);

-- Pembalik: PERSIS dua baris (satu per bahan), bukan satu baris agregat.
select is(
  (select count(*) from public.stok_gerakan
   where jenis = 'koreksi' and ref_tabel = 'transaksi' and ref_id = :trx)::int,
  2, 'pembalikan menulis dua baris stok_gerakan, satu per bahan -- bukan agregat'
);

select is( (select stok from public.v_stok_bahan where id = 950), 1000::numeric,
           'stok bean kembali seperti sebelum transaksi' );
select is( (select stok from public.v_stok_bahan where id = 951), 500::numeric,
           'stok cup kembali seperti sebelum transaksi' );

-- Baris kas asli tetap utuh.
select is(
  (select count(*) from public.kas_gerakan
   where kategori_kode = 'penjualan' and ref_tabel = 'transaksi' and ref_id = :trx
     and jumlah > 0)::int,
  1, 'baris kas_gerakan penjualan asli tetap ada, tidak diubah'
);

select is(
  (select jumlah from public.kas_gerakan
   where ref_tabel = 'transaksi' and ref_id = :trx and jumlah < 0),
  (-1::numeric) * :'total'::numeric,
  'pembalikan kas sebesar minus total transaksi asli'
);

select is( (select saldo from public.v_saldo_kas where id = 606), 0::numeric,
           'kas kembali seperti sebelum transaksi' );

-- ---------------------------------------------------------------------------
-- Pembatalan kedua: harus ditolak, dan TIDAK boleh membalik lagi (double
-- reversal). Kode P0015 berarti khusus "transaksi ini sudah dibatalkan",
-- berbeda dari P0013 (alasan kosong) dan P0014 (transaksi tidak ditemukan)
-- di atas.
-- ---------------------------------------------------------------------------
select tes_jadi('88888888-8888-8888-8888-888888888888');
select throws_ok(
  'select public.batalkan_transaksi(' || :trx || ', ''lagi'')',
  'P0015', null, 'batalkan_transaksi menolak pembatalan kedua atas transaksi yang sama'
);
reset role;

select is( (select stok from public.v_stok_bahan where id = 950), 1000::numeric,
           'percobaan batal kedua yang gagal tidak membalik stok lagi' );
select is( (select saldo from public.v_saldo_kas where id = 606), 0::numeric,
           'percobaan batal kedua yang gagal tidak membalik kas lagi' );

select * from finish();
rollback;
