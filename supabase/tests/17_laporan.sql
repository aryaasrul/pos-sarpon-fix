begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(14);

select has_function('public', 'laporan_laba_rugi', 'laporan_laba_rugi() ada');
select has_function('public', 'laporan_arus_kas', 'laporan_arus_kas() ada');
select has_function('public', 'untung_per_lot', 'untung_per_lot() ada');

select tes_buat_pengguna('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'owner', 'owner');
select tes_buat_pengguna('cccccccc-cccc-cccc-cccc-cccccccccccc', 'kasir2', 'kasir');
insert into public.shift (dibuka_oleh) values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (620, 'Laci', 'tunai');

insert into public.bahan (id, nama, jenis, satuan, lacak_stok, varian_id) overriding system value
  values (970, 'Gayo Lot Juli', 'bean', 'gram', true, tes_varian());
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari)
  values (970, 145.0000, current_date - 30);
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (970, 'beli', 1000);

insert into public.produk (id, nama, kategori, margin, pembulatan) overriding system value
  values (840, 'V60', 'manual brew', 0.30, 1000);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (740, 840, 1, current_date - 30);
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
  values (740, 'bean', null, 15);
select tes_daftarkan_bean();

select tes_jadi('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
-- 2 gelas: pendapatan 6000, hpp 4350 (15×145×2), laba kotor 1650
select public.buat_transaksi('[{"produk_id":840,"bahan_bean_id":970,"qty":2}]'::jsonb, 620);
select public.catat_kas(620, 'sewa', 1000, 'sewa uji');           -- beban 1000
select public.catat_kas(620, 'modal_masuk', 5000000, 'modal');    -- BUKAN pendapatan
select public.catat_kas(620, 'prive', 200000, 'ambil pribadi');   -- BUKAN beban
select public.catat_keluar_stok(970, 20, 'waste', 'dial-in');     -- susut 20×145 = 2900
reset role;

select is((select gelas from public.untung_per_lot() where lot_id = 970),
  2::numeric, 'owner dapat membaca jumlah gelas per lot sebagai numeric');
select is((select pendapatan from public.untung_per_lot() where lot_id = 970),
  6000::numeric, 'pendapatan per lot cocok dengan transaksi');
select is((select hpp from public.untung_per_lot() where lot_id = 970),
  4350::numeric, 'HPP per lot cocok dengan takaran terjual');
select is((select susut_gram from public.untung_per_lot() where lot_id = 970),
  20::numeric, 'susut per lot terpisah dari gelas terjual');

select is(
  (select pendapatan from public.laporan_laba_rugi(current_date - 1, current_date + 1)),
  6000::numeric, 'pendapatan hanya dari penjualan, bukan dari modal masuk'
);
select is(
  (select beban from public.laporan_laba_rugi(current_date - 1, current_date + 1)),
  1000::numeric, 'beban hanya sewa — prive tidak dihitung sebagai beban'
);
select is(
  (select susut from public.laporan_laba_rugi(current_date - 1, current_date + 1)),
  2900::numeric, 'susut 20 gram dinilai dengan harga lot'
);
select is(
  (select laba_bersih from public.laporan_laba_rugi(current_date - 1, current_date + 1)),
  -2250::numeric, 'laba bersih memotong beban dan susut'
);

-- Penegakan owner-only di RPC (bukan cuma loader). Killing mutation: hapus guard
-- peran -> kasir dapat angka parsial, bukan 42501.
select tes_jadi('cccccccc-cccc-cccc-cccc-cccccccccccc');
select throws_ok(
  $$ select * from public.laporan_laba_rugi(current_date - 1, current_date + 1) $$,
  '42501', null, 'laporan_laba_rugi menolak kasir'
);
select throws_ok(
  $$ select * from public.untung_per_lot() $$,
  '42501', null, 'untung_per_lot menolak kasir'
);
reset role;

-- Null-safe: pemanggil tanpa auth.uid() ditolak (membuktikan is distinct from).
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select * from public.laporan_arus_kas(current_date - 1, current_date + 1) $$,
  '42501', null, 'laporan_arus_kas menolak pemanggil tanpa auth.uid() (null-safe)'
);
reset role;

select * from finish();
rollback;
