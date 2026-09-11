begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(12);

select has_function('public', 'hitung_hpp', 'hitung_hpp() ada');
select has_view('public', 'v_harga_produk', 'view v_harga_produk ada');

-- Bahan: lot bean 145.000/kg = 145/gram; filter 500/pcs; cup 1.200/pcs
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value values
  (920, 'Gayo Lot Juni', 'bean',     'gram', true),
  (921, 'Kertas filter', 'non_bean', 'pcs',  false),
  (922, 'Cup + lid',     'non_bean', 'pcs',  false);

insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (920, 145.0000, '2026-01-01'),
  (921, 500.0000, '2026-01-01'),
  (922, 1200.0000, '2026-01-01');

insert into public.produk (id, nama, kategori, margin, pembulatan) overriding system value
  values (810, 'V60', 'manual brew', 0.30, 1000);

insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (710, 810, 1, '2026-01-01');

insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (710, 'bean',  null, 15),
  (710, 'tetap', 921,  1),
  (710, 'tetap', 922,  1);

-- 15 × 145 + 500 + 1200 = 3875
select is( public.hitung_hpp(810, 920, '2026-03-01'), 3875::numeric,
           'HPP V60 dengan lot Gayo = 3875' );

-- ceil(3875 × 1.3 / 1000) × 1000 = ceil(5.0375) × 1000 = 6000
select is( public.hitung_harga_jual(810, 3875), 6000::numeric,
           'harga jual = 6000' );

-- lot hanya muncul di v_harga_produk kalau stoknya masih ada
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (920, 'beli', 1000);

select is(
  (select harga_jual from public.v_harga_produk
   where produk_id = 810 and bahan_bean_id = 920),
  6000::numeric,
  'v_harga_produk menampilkan harga untuk lot yang masih bersisa'
);

-- Batas pembulatan: 10000 × 1.3 / 1000 = 13 tepat -- ceil() tidak boleh
-- menambah satu step pembulatan lagi kalau sudah pas kelipatan.
select is( public.hitung_harga_jual(810, 10000), 13000::numeric,
           'kelipatan pembulatan yang pas tidak dibulatkan naik lagi' );

-- Sedikit di atas kelipatan: 10000.01 × 1.3 / 1000 = 13.000013 -- harus
-- dibulatkan naik ke step pembulatan berikutnya (14000), bukan tetap 13000.
select is( public.hitung_harga_jual(810, 10000.01), 14000::numeric,
           'sedikit di atas kelipatan tetap dibulatkan naik ke step berikutnya' );

-- Produk harga_mode = 'tetap' (buku): HPP-nya tetap dihitung dari resep
-- (baris 'tetap' ke bahan berjenis 'barang'), tapi harga_jual = harga_tetap.
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (923, 'Filosofi Kopi', 'barang', 'pcs', false);
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (923, 30000.0000, '2026-01-01');
insert into public.produk (id, nama, kategori, harga_mode, harga_tetap) overriding system value
  values (811, 'Buku Filosofi Kopi', 'buku', 'tetap', 45000);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (711, 811, 1, '2026-01-01');
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (711, 'tetap', 923, 1);

select is( public.hitung_hpp(811, null, '2026-03-01'), 30000::numeric,
           'HPP buku = harga beli barang' );

-- p_hpp sengaja diisi angka yang sangat berbeda (1) untuk membuktikan cabang
-- harga_mode = 'tetap' benar-benar mengabaikan p_hpp/margin/pembulatan.
select is( public.hitung_harga_jual(811, 1), 45000::numeric,
           'harga_mode tetap mengabaikan p_hpp, pakai harga_tetap' );

select is(
  (select harga_jual from public.v_harga_produk
   where produk_id = 811 and bahan_bean_id is null),
  45000::numeric,
  'v_harga_produk menampilkan harga_tetap untuk produk buku'
);

-- Lot bean tanpa baris harga (harga_bahan() -> NULL): HPP harus NULL (tak
-- diketahui), BUKAN diam-diam dianggap 0 -- biji kopi gratis adalah bug, bukan
-- default yang aman.
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (924, 'Bean Tanpa Harga', 'bean', 'gram', true);

select is( public.hitung_hpp(810, 924, '2026-03-01'), null::numeric,
           'HPP dengan lot yang belum punya harga = NULL, bukan 0' );

select is(
  public.hitung_harga_jual(810, public.hitung_hpp(810, 924, '2026-03-01')),
  null::numeric,
  'harga jual ikut NULL kalau HPP tidak diketahui'
);

select * from finish();
rollback;
