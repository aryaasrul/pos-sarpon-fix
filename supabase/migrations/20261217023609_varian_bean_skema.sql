-- Varian bean dan daftar bean per menu (spec docs/specs/2026-12-17-varian-bean-design.md §4.1).
-- Varian = nama bean (Bajawa, Kuro, ...) yang dipakai ulang lintas pembelian; setiap lot bean
-- wajib punya varian. menu_bean = varian mana yang boleh dipakai sebuah menu, dan takarannya.

create table public.bean_varian (
  id          bigint  generated always as identity primary key,
  nama        text    not null check (length(btrim(nama)) > 0),
  jenis       text    not null check (jenis in ('espresso', 'filter', 'lainnya')),
  aktif       boolean not null default true,
  dibuat_pada timestamptz not null default now()
);
-- "Bajawa" dan "bajawa " adalah varian yang sama.
create unique index bean_varian_nama_unik on public.bean_varian (lower(btrim(nama)));

alter table public.bahan add column varian_id bigint references public.bean_varian(id) on delete restrict;
create index bahan_varian on public.bahan (varian_id) where varian_id is not null;

create table public.menu_bean (
  produk_id bigint        not null references public.produk(id)      on delete cascade,
  varian_id bigint        not null references public.bean_varian(id) on delete restrict,
  gram      numeric(12,3) not null check (gram > 0),
  primary key (produk_id, varian_id)
);
create index menu_bean_varian on public.menu_bean (varian_id);

alter table public.bean_varian enable row level security;
alter table public.menu_bean   enable row level security;

-- Master data: semua pengguna terautentikasi membaca (kasir butuh untuk papan menu),
-- hanya owner yang menulis. Pola sama dengan kas_wadah.
create policy bean_varian_baca on public.bean_varian
  for select to authenticated using ( true );
create policy bean_varian_kelola on public.bean_varian
  for all to authenticated
  using ( privat.peran_saya() = 'owner' ) with check ( privat.peran_saya() = 'owner' );
create policy menu_bean_baca on public.menu_bean
  for select to authenticated using ( true );
create policy menu_bean_kelola on public.menu_bean
  for all to authenticated
  using ( privat.peran_saya() = 'owner' ) with check ( privat.peran_saya() = 'owner' );

revoke all on table public.bean_varian, public.menu_bean from anon;
revoke all on sequence public.bean_varian_id_seq from anon;

-- Data yang ada: lot Bajawa (satu-satunya lot di production saat ini) mendapat varian
-- Bajawa (Espresso). Lot bean lain, bila ada, mendapat varian bernama sama dengan lotnya
-- berjenis 'lainnya' supaya constraint di bawah bisa divalidasi; owner bisa mengubahnya.
insert into public.bean_varian (nama, jenis)
select distinct on (lower(btrim(b.nama))) btrim(b.nama),
       case when lower(btrim(b.nama)) = 'bajawa' then 'espresso' else 'lainnya' end
from public.bahan b
where b.jenis = 'bean'
order by lower(btrim(b.nama)), b.id;

update public.bahan b
set varian_id = v.id
from public.bean_varian v
where b.jenis = 'bean' and lower(btrim(b.nama)) = lower(btrim(v.nama));

alter table public.bahan add constraint bean_wajib_varian
  check ((jenis = 'bean') = (varian_id is not null)) not valid;
alter table public.bahan validate constraint bean_wajib_varian;
