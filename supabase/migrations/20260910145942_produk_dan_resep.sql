create table public.produk (
  id          bigint  generated always as identity primary key,
  nama        text    not null check (length(btrim(nama)) > 0),
  kategori    text    not null,
  aktif       boolean not null default true,
  harga_mode  text    not null default 'turunan' check (harga_mode in ('turunan','tetap')),
  harga_tetap numeric(14,2) check (harga_tetap is null or harga_tetap >= 0),
  margin      numeric(5,4)  not null default 0.30 check (margin >= 0),
  pembulatan  integer       not null default 1000 check (pembulatan > 0),
  biaya_lain  numeric(14,2) not null default 0 check (biaya_lain >= 0),
  dibuat_pada timestamptz   not null default now(),

  constraint harga_tetap_wajib check (harga_mode <> 'tetap' or harga_tetap is not null)
);

create index produk_aktif on public.produk (aktif) where aktif;

create table public.resep_versi (
  id           bigint  generated always as identity primary key,
  produk_id    bigint  not null references public.produk(id) on delete restrict,
  versi        integer not null check (versi > 0),
  berlaku_dari date    not null,
  catatan      text,
  dibuat_oleh  uuid    references public.pengguna(id) on delete restrict,
  dibuat_pada  timestamptz not null default now(),
  unique (produk_id, versi),
  unique (produk_id, berlaku_dari)
);

create index resep_versi_lookup on public.resep_versi (produk_id, berlaku_dari desc);

create table public.resep_baris (
  id             bigint generated always as identity primary key,
  resep_versi_id bigint not null references public.resep_versi(id) on delete cascade,
  peran          text   not null check (peran in ('bean','tetap')),
  bahan_id       bigint references public.bahan(id) on delete restrict,
  jumlah         numeric(12,3) not null check (jumlah > 0),

  -- Slot bean sengaja kosong: bean-nya dipilih saat penjualan.
  constraint slot_bean_kosong check (
    (peran = 'bean'  and bahan_id is null) or
    (peran = 'tetap' and bahan_id is not null)
  )
);

create unique index satu_slot_bean on public.resep_baris (resep_versi_id) where peran = 'bean';
create index resep_baris_versi on public.resep_baris (resep_versi_id);

-- Versi resep yang berlaku pada suatu tanggal.
create function public.resep_aktif(p_produk_id bigint, p_tanggal date default current_date)
returns bigint
language sql stable security invoker set search_path = public, pg_temp as $$
  select id from public.resep_versi
  where produk_id = p_produk_id and berlaku_dari <= p_tanggal
  order by berlaku_dari desc
  limit 1
$$;

revoke execute on function public.resep_aktif(bigint, date) from public;
grant  execute on function public.resep_aktif(bigint, date) to authenticated;

alter table public.produk      enable row level security;
alter table public.resep_versi enable row level security;
alter table public.resep_baris enable row level security;

create policy produk_baca on public.produk
  for select to authenticated using ( true );
create policy produk_kelola on public.produk
  for all to authenticated
  using ( privat.peran_saya() = 'owner' ) with check ( privat.peran_saya() = 'owner' );

create policy resep_versi_baca on public.resep_versi
  for select to authenticated using ( true );
create policy resep_versi_kelola on public.resep_versi
  for all to authenticated
  using ( privat.peran_saya() = 'owner' ) with check ( privat.peran_saya() = 'owner' );

create policy resep_baris_baca on public.resep_baris
  for select to authenticated using ( true );
create policy resep_baris_kelola on public.resep_baris
  for all to authenticated
  using ( privat.peran_saya() = 'owner' ) with check ( privat.peran_saya() = 'owner' );
