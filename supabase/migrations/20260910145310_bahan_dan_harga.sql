create table public.bahan (
  id          bigint  generated always as identity primary key,
  nama        text    not null check (length(btrim(nama)) > 0),
  jenis       text    not null check (jenis in ('bean','non_bean','barang')),
  satuan      text    not null check (satuan in ('gram','ml','pcs')),
  lacak_stok  boolean not null default false,
  aktif       boolean not null default true,
  kelompok    text,
  roaster     text,
  proses      text,
  tgl_roast   date,
  tgl_terima  date,
  catatan     text,
  dibuat_pada timestamptz not null default now(),

  -- Satu lot bean = satu baris. Selalu gram, selalu dilacak.
  constraint bean_wajib_gram check (jenis <> 'bean' or (satuan = 'gram' and lacak_stok))
);

create index bahan_aktif   on public.bahan (aktif) where aktif;
create index bahan_jenis   on public.bahan (jenis);
create index bahan_kelompok on public.bahan (kelompok) where kelompok is not null;

create table public.bahan_harga (
  id           bigint  generated always as identity primary key,
  bahan_id     bigint  not null references public.bahan(id) on delete restrict,
  harga_satuan numeric(14,4) not null check (harga_satuan >= 0),
  berlaku_dari date    not null,
  catatan      text,
  dibuat_pada  timestamptz not null default now(),
  unique (bahan_id, berlaku_dari)
);

create index bahan_harga_lookup on public.bahan_harga (bahan_id, berlaku_dari desc);

-- Harga yang berlaku pada suatu tanggal. Untuk lot bean hanya ada satu baris
-- yang tidak pernah berubah; untuk non-bean baris bertambah tiap harga naik.
create function public.harga_bahan(p_bahan_id bigint, p_tanggal date default current_date)
returns numeric
language sql stable security invoker set search_path = public, pg_temp as $$
  select harga_satuan
  from public.bahan_harga
  where bahan_id = p_bahan_id and berlaku_dari <= p_tanggal
  order by berlaku_dari desc
  limit 1
$$;

revoke execute on function public.harga_bahan(bigint, date) from public;
grant  execute on function public.harga_bahan(bigint, date) to authenticated;

alter table public.bahan       enable row level security;
alter table public.bahan_harga enable row level security;

create policy bahan_baca on public.bahan
  for select to authenticated using ( true );

create policy bahan_kelola on public.bahan
  for all to authenticated
  using      ( privat.peran_saya() = 'owner' )
  with check ( privat.peran_saya() = 'owner' );

create policy bahan_harga_baca on public.bahan_harga
  for select to authenticated using ( true );

create policy bahan_harga_kelola on public.bahan_harga
  for all to authenticated
  using      ( privat.peran_saya() = 'owner' )
  with check ( privat.peran_saya() = 'owner' );
