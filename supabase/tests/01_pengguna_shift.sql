begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(12);

select has_table('public', 'pengguna', 'tabel pengguna ada');
select has_table('public', 'shift', 'tabel shift ada');
select has_function('privat', 'peran_saya', 'privat.peran_saya() ada');

select ok(
  (select relrowsecurity from pg_class where oid = 'public.pengguna'::regclass),
  'RLS aktif di pengguna'
);

-- peran wajib salah satu dari dua nilai
select throws_ok(
  $$ insert into public.pengguna (id, nama, peran)
     values ('11111111-1111-1111-1111-111111111111', 'X', 'manajer') $$,
  '23514',
  null,
  'peran di luar owner/kasir ditolak'
);

-- hanya boleh ada satu shift terbuka
select tes_buat_pengguna('22222222-2222-2222-2222-222222222222', 'owner', 'owner');
insert into public.shift (dibuka_oleh, kas_awal)
values ('22222222-2222-2222-2222-222222222222', 100000);

select throws_ok(
  $$ insert into public.shift (dibuka_oleh, kas_awal)
     values ('22222222-2222-2222-2222-222222222222', 50000) $$,
  '23505',
  null,
  'shift kedua yang masih terbuka ditolak'
);

-- setelah ditutup, shift baru boleh dibuka
update public.shift set ditutup_pada = now(),
       ditutup_oleh = '22222222-2222-2222-2222-222222222222'
where ditutup_pada is null;

select lives_ok(
  $$ insert into public.shift (dibuka_oleh, kas_awal)
     values ('22222222-2222-2222-2222-222222222222', 50000) $$,
  'shift baru boleh dibuka setelah yang lama ditutup'
);

select is(
  (select privat.shift_terbuka()),
  (select id from public.shift where ditutup_pada is null),
  'privat.shift_terbuka() mengembalikan shift yang terbuka'
);

-- ---------------------------------------------------------------------------
-- Carry-forward Task 14 item C: sampai di sini semua assertion di atas
-- berjalan sebagai role postgres (superuser), yang menembus RLS sepenuhnya --
-- jadi belum ada satupun bukti bahwa policy pengguna/shift benar-benar
-- MENYARING, bukan cuma "aktif" (flag relrowsecurity). Blok di bawah memakai
-- tes_jadi(...) untuk sungguh-sungguh jadi role authenticated dan menguji
-- perilaku policy.
-- ---------------------------------------------------------------------------
select tes_buat_pengguna('33333333-3333-3333-3333-333333333333', 'kasir1', 'kasir');
select tes_buat_pengguna('44444444-4444-4444-4444-444444444444', 'kasir2', 'kasir');

select tes_jadi('33333333-3333-3333-3333-333333333333');
select is(
  (select count(*)::int from public.pengguna),
  1,
  'kasir hanya melihat baris pengguna miliknya sendiri'
);

select throws_ok(
  $$ insert into public.pengguna (id, nama, peran)
     values ('55555555-5555-5555-5555-555555555555', 'Nakal', 'kasir') $$,
  '42501', null, 'kasir tidak boleh menambah pengguna baru'
);
reset role;

-- kasir tidak boleh menutup/mengubah shift milik orang lain (owner). UPDATE
-- yang policy-nya tidak mengizinkan akses baris (using gagal) TIDAK melempar
-- error -- baris itu diam-diam tidak ikut ter-update (0 baris), beda dari
-- WITH CHECK yang melempar 42501. Makanya diverifikasi lewat nilai kolom
-- yang tetap tidak berubah, bukan throws_ok.
select tes_jadi('33333333-3333-3333-3333-333333333333');
update public.shift set catatan = 'usil oleh kasir1' where ditutup_pada is null;
reset role;

select is(
  (select catatan from public.shift where ditutup_pada is null),
  null,
  'kasir tidak bisa mengubah shift yang dibuka owner'
);

-- Pemanggil authenticated tanpa klaim 'sub' (auth.uid() NULL): pengecekan
-- role dan kepemilikan yang berbasis NULL harus fail-safe (tidak ada baris
-- yang terlihat), sama seperti pola null-safety yang sudah dipakai di RPC
-- (is distinct from / is null) -- ini pembuktiannya di level RLS langsung,
-- bukan cuma di badan function.
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select is(
  (select count(*)::int from public.pengguna),
  0,
  'pemanggil tanpa auth.uid() tidak melihat pengguna manapun'
);
reset role;

select * from finish();
rollback;
