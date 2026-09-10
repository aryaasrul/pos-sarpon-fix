create table public.pengguna (
  id     uuid    primary key references auth.users(id) on delete restrict,
  nama   text    not null,
  peran  text    not null default 'kasir' check (peran in ('owner','kasir')),
  aktif  boolean not null default true
);

create table public.shift (
  id           bigint  generated always as identity primary key,
  dibuka_oleh  uuid    not null references public.pengguna(id) on delete restrict,
  dibuka_pada  timestamptz not null default now(),
  kas_awal     numeric(14,2) not null default 0 check (kas_awal >= 0),
  ditutup_oleh uuid    references public.pengguna(id) on delete restrict,
  ditutup_pada timestamptz,
  catatan      text,

  constraint tutup_lengkap check (
    (ditutup_pada is null and ditutup_oleh is null) or
    (ditutup_pada is not null and ditutup_oleh is not null)
  )
);

create unique index satu_shift_terbuka on public.shift ((true)) where ditutup_pada is null;
create index shift_dibuka_pada on public.shift (dibuka_pada desc);

alter table public.pengguna enable row level security;
alter table public.shift    enable row level security;

-- Peran disimpan di tabel ini, BUKAN di auth.users.raw_user_meta_data:
-- metadata itu bisa diubah sendiri oleh user lewat API auth, sehingga tidak
-- aman dipakai untuk otorisasi.
create function privat.peran_saya() returns text
language sql stable security definer set search_path = privat, public, pg_temp as $$
  select peran from public.pengguna where id = (select auth.uid()) and aktif
$$;

create function privat.shift_terbuka() returns bigint
language sql stable security definer set search_path = privat, public, pg_temp as $$
  select id from public.shift where ditutup_pada is null
$$;

revoke execute on function privat.peran_saya()    from public;
revoke execute on function privat.shift_terbuka() from public;
grant  execute on function privat.peran_saya()    to authenticated;
grant  execute on function privat.shift_terbuka() to authenticated;

-- pengguna: siapa pun yang login membaca dirinya sendiri; owner membaca semua.
create policy pengguna_baca on public.pengguna
  for select to authenticated
  using ( id = (select auth.uid()) or privat.peran_saya() = 'owner' );

create policy pengguna_kelola on public.pengguna
  for all to authenticated
  using      ( privat.peran_saya() = 'owner' )
  with check ( privat.peran_saya() = 'owner' );

-- shift: semua yang login boleh membaca dan membuka; hanya owner boleh mengubah
-- shift milik orang lain.
create policy shift_baca on public.shift
  for select to authenticated using ( true );

create policy shift_buka on public.shift
  for insert to authenticated
  with check ( dibuka_oleh = (select auth.uid()) );

create policy shift_tutup on public.shift
  for update to authenticated
  using      ( dibuka_oleh = (select auth.uid()) or privat.peran_saya() = 'owner' )
  with check ( dibuka_oleh = (select auth.uid()) or privat.peran_saya() = 'owner' );
