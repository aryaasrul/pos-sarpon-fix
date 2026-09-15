create table public.kas_wadah (
  id     bigint  generated always as identity primary key,
  nama   text    not null unique check (length(btrim(nama)) > 0),
  jenis  text    not null check (jenis in ('tunai','bank','ewallet')),
  aktif  boolean not null default true
);

create table public.kas_kategori (
  kode      text primary key,
  nama      text not null,
  tipe_akun text not null check (tipe_akun in
              ('pendapatan','persediaan','beban','ekuitas','transfer')),
  arah      text not null check (arah in ('masuk','keluar','dua_arah'))
);

-- tipe_akun adalah kunci laporan laba rugi: persediaan, ekuitas, dan transfer
-- TIDAK masuk perhitungan laba.
insert into public.kas_kategori (kode, nama, tipe_akun, arah) values
  ('penjualan',     'Penjualan',                  'pendapatan', 'masuk'),
  ('belanja_bahan', 'Belanja bean & bahan',       'persediaan', 'keluar'),
  ('sewa',          'Sewa tempat',                'beban',      'keluar'),
  ('listrik_air',   'Listrik & air',              'beban',      'keluar'),
  ('gaji',          'Gaji & upah',                'beban',      'keluar'),
  ('internet',      'Internet',                   'beban',      'keluar'),
  ('perlengkapan',  'Perlengkapan & alat',        'beban',      'keluar'),
  ('biaya_admin',   'Potongan QRIS / admin bank', 'beban',      'keluar'),
  ('lain_lain',     'Lain-lain',                  'beban',      'keluar'),
  ('modal_masuk',   'Setoran modal',              'ekuitas',    'masuk'),
  ('prive',         'Ambil uang pribadi',         'ekuitas',    'keluar'),
  ('saldo_awal',    'Saldo awal',                 'ekuitas',    'dua_arah'),
  ('transfer',      'Pindah antar wadah',         'transfer',   'dua_arah'),
  ('selisih_kas',   'Selisih tutup kasir',        'beban',      'dua_arah');

create table public.kas_gerakan (
  id            bigint  generated always as identity primary key,
  wadah_id      bigint  not null references public.kas_wadah(id)     on delete restrict,
  kategori_kode text    not null references public.kas_kategori(kode) on delete restrict,
  jumlah        numeric(14,2) not null check (jumlah <> 0),   -- + masuk, − keluar
  ref_tabel     text,
  ref_id        bigint,
  pasangan_id   bigint  references public.kas_gerakan(id) on delete restrict,
  catatan       text,
  dicatat_oleh  uuid    references public.pengguna(id) on delete restrict,
  shift_id      bigint  references public.shift(id) on delete restrict,
  terjadi_pada  timestamptz not null default now()
);

create index kas_gerakan_wadah    on public.kas_gerakan (wadah_id);
create index kas_gerakan_waktu    on public.kas_gerakan (terjadi_pada desc);
create index kas_gerakan_kategori on public.kas_gerakan (kategori_kode);
create index kas_gerakan_shift    on public.kas_gerakan (shift_id) where shift_id is not null;

create trigger kas_gerakan_append_only
  before update or delete on public.kas_gerakan
  for each row execute function privat.tolak_ubah_ledger();

create table public.tutup_kasir (
  id           bigint  generated always as identity primary key,
  tanggal      date    not null,
  wadah_id     bigint  not null references public.kas_wadah(id) on delete restrict,
  saldo_sistem numeric(14,2) not null,
  saldo_fisik  numeric(14,2) not null,
  selisih      numeric(14,2) generated always as (saldo_fisik - saldo_sistem) stored,
  catatan      text,
  ditutup_oleh uuid    references public.pengguna(id) on delete restrict,
  ditutup_pada timestamptz not null default now(),
  unique (tanggal, wadah_id)
);

create view public.v_saldo_kas with (security_invoker = true) as
select w.id, w.nama, w.jenis, coalesce(sum(g.jumlah), 0) as saldo
from public.kas_wadah w
left join public.kas_gerakan g on g.wadah_id = w.id
group by w.id, w.nama, w.jenis;

alter table public.kas_wadah    enable row level security;
alter table public.kas_kategori enable row level security;
alter table public.kas_gerakan  enable row level security;
alter table public.tutup_kasir  enable row level security;

create policy kas_wadah_baca on public.kas_wadah
  for select to authenticated using ( true );
create policy kas_wadah_kelola on public.kas_wadah
  for all to authenticated
  using ( privat.peran_saya() = 'owner' ) with check ( privat.peran_saya() = 'owner' );

create policy kas_kategori_baca on public.kas_kategori
  for select to authenticated using ( true );

-- Uang adalah urusan owner. Kasir hanya melihat gerakan pada shift-nya sendiri
-- yang masih terbuka, supaya bisa menutup kasir tanpa melihat laba atau modal.
create policy kas_gerakan_baca on public.kas_gerakan
  for select to authenticated
  using (
    privat.peran_saya() = 'owner'
    or (shift_id is not null and shift_id = privat.shift_terbuka()
        and dicatat_oleh = (select auth.uid()))
  );

create policy kas_gerakan_kelola on public.kas_gerakan
  for insert to authenticated
  with check ( privat.peran_saya() = 'owner' );

create policy tutup_kasir_baca on public.tutup_kasir
  for select to authenticated
  using ( privat.peran_saya() = 'owner' or ditutup_oleh = (select auth.uid()) );
create policy tutup_kasir_kelola on public.tutup_kasir
  for all to authenticated
  using ( privat.peran_saya() = 'owner' ) with check ( privat.peran_saya() = 'owner' );

-- Grant ini DICABUT lagi dan TIDAK dikembalikan oleh
-- 20260912154519_kunci_hak_akses.sql: karena view wajib security_invoker,
-- sum() di dalamnya berjalan di bawah kas_gerakan_baca dan memberi kasir
-- angka saldo yang salah alih-alih menolak. Alasan lengkapnya ada di
-- migration itu. Baris ini dipertahankan mengikuti pola migration lain
-- (tiap migration memberi grant naif, lockdown yang jadi otoritas akhir).
grant select on public.v_saldo_kas to authenticated;
