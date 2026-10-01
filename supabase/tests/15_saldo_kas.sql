-- RPC saldo_kas() menggantikan baca langsung v_saldo_kas dari UI. View itu
-- security_invoker, jadi untuk kasir sum()-nya jalan di bawah policy
-- kas_gerakan_baca (shift sendiri) dan membalikkan angka SALAH alih-alih
-- menolak — SELECT-nya karenanya dicabut dari authenticated di
-- 20260912154519_kunci_hak_akses.sql. Satu-satunya jawaban soal saldo yang
-- boleh dipakai UI adalah RPC SECURITY DEFINER ini, owner-only.
begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(6);

select has_function('public', 'saldo_kas', 'saldo_kas() ada');

-- Hak akses diperiksa lewat katalog, BUKAN lewat pemanggilan sebagai anon
-- (amandemen §1.3): badan function juga menolak pemanggil tanpa identitas
-- dengan errcode-nya sendiri, jadi test lewat pemanggilan akan lolos baik
-- revoke-nya ada maupun tidak.
select ok(
  not has_function_privilege('anon', 'public.saldo_kas()', 'execute'),
  'anon tidak punya EXECUTE di saldo_kas()'
);

select tes_buat_pengguna('77777777-7777-7777-7777-777777777777', 'owner', 'owner');
select tes_buat_pengguna('88888888-8888-8888-8888-888888888888', 'kasir1', 'kasir');
insert into public.kas_wadah (id, nama, jenis) overriding system value values
  (608, 'Laci', 'tunai'),
  (609, 'Bank', 'bank');
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah)
  values (608, 'modal_masuk', 5000000);
-- wadah 609 sengaja tanpa gerakan -> coalesce(sum,0) = 0.

select tes_jadi('77777777-7777-7777-7777-777777777777');
select is(
  (select saldo from public.saldo_kas() where id = 608),
  5000000::numeric,
  'owner: wadah dengan modal_masuk 5.000.000 -> saldo 5.000.000'
);
select is(
  (select saldo from public.saldo_kas() where id = 609),
  0::numeric,
  'owner: wadah tanpa gerakan -> saldo 0 (coalesce, bukan null)'
);
reset role;

-- Kasir ditolak: saldo adalah urusan owner (design intent: "menutup kasir
-- tanpa melihat laba atau modal"). 42501 ini datang dari guard peran di
-- badan function, BUKAN dari revoke anon — kasir punya EXECUTE ke
-- authenticated. Killing mutation: ganti `is distinct from` -> `<>` membuat
-- pemanggil NULL-role lolos (lihat test tanpa sub di bawah), tapi untuk
-- peran non-null 'kasir' `<>` dan `is distinct from` identik — jadi test ini
-- TIDAK membuktikan null-safety, hanya membuktikan tolakan kasir biasa.
select tes_jadi('88888888-8888-8888-8888-888888888888');
select throws_ok(
  $$ select * from public.saldo_kas() $$,
  '42501', null, 'saldo_kas menolak kasir (bukan owner)'
);
reset role;

-- Killing mutation §1.4 yang SESUNGUHNYA: pemanggil tanpa baris pengguna
-- aktif membuat peran_saya() NULL. `NULL <> 'owner'` bernilai NULL (bukan
-- true) -> raise tidak menyala -> function mengembalikan saldo -> test merah.
-- Hanya `is distinct from` yang memperlakukan NULL sebagai "bukan owner"
-- tegas. Test kasir di atas tidak menutupi ini karena untuk nilai non-null
-- keduanya berperilaku identik.
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select throws_ok(
  $$ select * from public.saldo_kas() $$,
  '42501', null,
  'saldo_kas menolak pemanggil tanpa auth.uid() (null-safe, bukan hanya bukan-owner)'
);
reset role;

select * from finish();
rollback;
