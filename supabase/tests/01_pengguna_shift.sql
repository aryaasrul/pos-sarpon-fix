begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(8);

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

select * from finish();
rollback;
