begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(12);

select has_function('public', 'takaran_bean', array['bigint', 'bigint'], 'takaran_bean() ada');

-- ---------------------------------------------------------------------------
-- Fixture: menu A dan B sama-sama berslot bean. Varian V1 terdaftar di A (18 g)
-- dan B (25 g); varian V2 tidak terdaftar di menu mana pun.
-- ---------------------------------------------------------------------------
select tes_buat_pengguna('86666666-6666-6666-6666-666666666661', 'owner', 'owner');

insert into public.kas_wadah (id, nama, jenis) overriding system value values (926, 'Laci Uji', 'tunai');
insert into public.bean_varian (id, nama, jenis) overriding system value values
  (926001, 'Varian Satu', 'espresso'),
  (926002, 'Varian Dua',  'filter');
insert into public.bahan (id, nama, jenis, satuan, lacak_stok, varian_id) overriding system value values
  (926101, 'Lot Satu', 'bean', 'gram', true, 926001),
  (926102, 'Lot Dua',  'bean', 'gram', true, 926002);
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (926101, 300, current_date - 1),
  (926102, 300, current_date - 1);
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (926101, 'beli', 1000), (926102, 'beli', 1000);

insert into public.produk (id, nama, kategori, biaya_lain, margin, pembulatan) overriding system value values
  (926201, 'Menu A', 'uji', 1000, 0, 1),
  (926202, 'Menu B', 'uji', 1000, 0, 1);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value values
  (926301, 926201, 1, current_date - 1),
  (926302, 926202, 1, current_date - 1);
-- Takaran slot sengaja 99: tidak boleh lagi dipakai untuk HPP maupun stok.
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (926301, 'bean', null, 99),
  (926302, 'bean', null, 99);
insert into public.menu_bean (produk_id, varian_id, gram) values
  (926201, 926001, 18),
  (926202, 926001, 25);

-- ---------------------------------------------------------------------------
-- Papan menu dan HPP
-- ---------------------------------------------------------------------------
select is((select count(*)::int from public.v_harga_produk where bahan_bean_id = 926101), 2,
  'lot dari varian terdaftar muncul di kedua menu');
select is((select count(*)::int from public.v_harga_produk where bahan_bean_id = 926102), 0,
  'lot dari varian tidak terdaftar tidak muncul');
select is(public.hitung_hpp(926201, 926101), 1000 + 18 * 300::numeric, 'HPP menu A memakai takaran 18 g');
select is(public.hitung_hpp(926202, 926101), 1000 + 25 * 300::numeric, 'HPP menu B memakai takaran 25 g');
select is(public.hitung_hpp(926201, 926102), null::numeric, 'HPP kombinasi tidak terdaftar adalah NULL');

-- ---------------------------------------------------------------------------
-- Transaksi
-- ---------------------------------------------------------------------------
insert into public.shift (dibuka_oleh, kas_awal) values ('86666666-6666-6666-6666-666666666661', 0);
select tes_jadi('86666666-6666-6666-6666-666666666661');

select throws_ok(
  $$ select public.buat_transaksi('[{"produk_id":926201,"bahan_bean_id":926102,"qty":1}]'::jsonb, 926) $$,
  'P0026', null, 'kombinasi menu × varian tidak terdaftar ditolak');

select lives_ok(
  $$ select public.buat_transaksi('[{"produk_id":926201,"bahan_bean_id":926101,"qty":2}]'::jsonb, 926) $$,
  'menu A × lot satu qty 2 terjual');
select is((select sum(jumlah) from public.stok_gerakan where bahan_id = 926101 and jenis = 'jual'), -36::numeric,
  'potongan stok menu A = 18 g × 2');

select lives_ok(
  $$ select public.buat_transaksi('[{"produk_id":926202,"bahan_bean_id":926101,"qty":1}]'::jsonb, 926) $$,
  'menu B × lot satu qty 1 terjual');
select is((select sum(jumlah) from public.stok_gerakan where bahan_id = 926101 and jenis = 'jual'), -61::numeric,
  'potongan stok menu B = 25 g (kumulatif 61)');
reset role;

update public.bahan set aktif = false where id = 926101;
select is((select count(*)::int from public.v_harga_produk where bahan_bean_id = 926101), 0,
  'lot nonaktif tetap hilang dari papan menu');

select * from finish();
rollback;
