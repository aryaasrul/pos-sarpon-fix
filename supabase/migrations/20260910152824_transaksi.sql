create sequence public.transaksi_nomor_seq;

-- Menggantikan generate_transaction_code() lama yang presisinya hanya sampai
-- detik dan bisa bertabrakan dengan constraint UNIQUE.
create function public.nomor_transaksi() returns text
language sql volatile security invoker set search_path = public, pg_temp as $$
  select 'TRX-' || to_char(now(), 'YYYYMMDD') || '-' ||
         lpad(nextval('public.transaksi_nomor_seq')::text, 6, '0')
$$;

create table public.transaksi (
  id                bigint  generated always as identity primary key,
  nomor             text    not null unique,
  shift_id          bigint  references public.shift(id) on delete restrict,
  wadah_id          bigint  not null references public.kas_wadah(id) on delete restrict,
  total             numeric(14,2) not null check (total >= 0),
  catatan           text,
  dicatat_oleh      uuid    references public.pengguna(id) on delete restrict,
  client_request_id uuid    unique,
  terjadi_pada      timestamptz not null default now(),
  dibatalkan_pada   timestamptz,
  dibatalkan_oleh   uuid    references public.pengguna(id) on delete restrict,
  alasan_batal      text,

  constraint batal_lengkap check (
    (dibatalkan_pada is null and dibatalkan_oleh is null and alasan_batal is null) or
    (dibatalkan_pada is not null and dibatalkan_oleh is not null and alasan_batal is not null)
  )
);

create index transaksi_waktu on public.transaksi (terjadi_pada desc);
create index transaksi_shift on public.transaksi (shift_id) where shift_id is not null;
create index transaksi_aktif on public.transaksi (terjadi_pada desc)
  where dibatalkan_pada is null;

-- Catatan skala uang: harga_satuan dan hpp_satuan sengaja numeric(14,2), BUKAN
-- numeric(12,2) seperti draf spec awal — sama seperti koreksi di Task 4,
-- mengikuti Global Constraint "semua uang: numeric(14,2)".
create table public.transaksi_item (
  id             bigint  generated always as identity primary key,
  transaksi_id   bigint  not null references public.transaksi(id)   on delete restrict,
  produk_id      bigint  not null references public.produk(id)      on delete restrict,
  resep_versi_id bigint  references public.resep_versi(id)          on delete restrict,
  bahan_bean_id  bigint  references public.bahan(id)                on delete restrict,
  nama_snapshot  text    not null,
  bean_snapshot  text,
  qty            integer not null check (qty > 0),
  harga_satuan   numeric(14,2) not null check (harga_satuan >= 0),
  hpp_satuan     numeric(14,2) not null check (hpp_satuan >= 0),
  total          numeric(14,2) generated always as (harga_satuan * qty) stored,
  laba           numeric(14,2) generated always as ((harga_satuan - hpp_satuan) * qty) stored
);

create index transaksi_item_transaksi on public.transaksi_item (transaksi_id);
create index transaksi_item_produk    on public.transaksi_item (produk_id);

-- Revoke dari PUBLIC saja TIDAK CUKUP di Supabase: api.auto_expose_new_tables
-- memberi EXECUTE ke anon/authenticated/service_role secara INDIVIDUAL lewat
-- ALTER DEFAULT PRIVILEGES, bukan lewat pseudo-role PUBLIC — jadi revoke dari
-- PUBLIC tidak menyentuh grant anon tersebut. Revoke dari anon di bawah ini
-- bukan duplikat dari baris di atasnya; keduanya menyasar target yang berbeda
-- dan sama-sama diperlukan.
revoke execute on function public.nomor_transaksi() from public;
revoke execute on function public.nomor_transaksi() from anon;
grant  execute on function public.nomor_transaksi() to authenticated;

alter table public.transaksi      enable row level security;
alter table public.transaksi_item enable row level security;

-- Sengaja tidak ada policy INSERT: penjualan hanya lewat RPC buat_transaksi().
create policy transaksi_baca on public.transaksi
  for select to authenticated using ( true );

create policy transaksi_batal on public.transaksi
  for update to authenticated
  using      ( privat.peran_saya() = 'owner' )
  with check ( privat.peran_saya() = 'owner' );

create policy transaksi_item_baca on public.transaksi_item
  for select to authenticated using ( true );
