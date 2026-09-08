# Tahap 0b — Schema Baru Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Membangun schema database lengkap untuk POS baru — 14 tabel, 3 view, 7 RPC, dan model akses RLS — terbukti benar lewat pgTAP di stack Supabase lokal, tanpa menyentuh data produksi.

**Architecture:** Model ledger. Stok dan uang disimpan sebagai baris gerakan append-only; saldo adalah hasil agregasi, bukan kolom yang di-`UPDATE`. Seluruh penulisan ledger melewati RPC `SECURITY DEFINER`; tidak ada trigger yang menyentuh stok atau kas. Harga jual dan HPP dihitung di SQL dan hanya di SQL.

**Tech Stack:** PostgreSQL 17, Supabase CLI (stack lokal via Docker), pgTAP.

**Spec:** [`docs/specs/2026-09-08-rombak-pos-sveltekit-design.md`](../specs/2026-09-08-rombak-pos-sveltekit-design.md)

## Global Constraints

- **Repo:** sama dengan aplikasi lama. Kode baru di `supabase/`; file aplikasi lama tidak disentuh sampai cutover.
- **Database pengembangan:** stack Supabase **lokal** saja. Dilarang menjalankan migration apa pun ke project remote `rnohilsczuqdcsquhpmp` dalam tahap ini.
- **Docker** dinyalakan hanya saat dibutuhkan: `sudo systemctl start docker`.
- **Supabase CLI** dipanggil lewat `npx supabase@2.117.0` (jangan install global, jangan ganti versi tanpa alasan).
- **Bahasa identifier:** Bahasa Indonesia, `snake_case`. Tabel bentuk tunggal (`bahan`, bukan `bahan_bahan`).
- **Semua PK:** `bigint generated always as identity`, kecuali `pengguna` yang `uuid` mengikuti `auth.users`.
- **Semua uang:** `numeric(14,2)`. **Harga per satuan:** `numeric(14,4)`. **Kuantitas stok:** `numeric(14,3)`.
- **Semua FK dari tabel riwayat** (`transaksi_item`, `stok_gerakan`, `kas_gerakan`) memakai `ON DELETE RESTRICT`. Tidak boleh ada `SET NULL` atau `CASCADE` di jalur riwayat.
- **Setiap tabel wajib `enable row level security`.** Tabel tanpa policy = tidak bisa diakses siapa pun kecuali lewat RPC `SECURITY DEFINER`.
- **Setiap view wajib `with (security_invoker = true)`.**
- **Setiap function baru:** `revoke execute ... from public;` lalu grant eksplisit.
- **Dilarang membuat trigger apa pun pada `transaksi`, `transaksi_item`, `stok_gerakan`, `kas_gerakan`** kecuali trigger penolak UPDATE/DELETE di Task 6. Ini aturan yang lahir dari bug potong-dobel; Task 16 mengujinya.
- **Buat file migration selalu dengan** `npx supabase@2.117.0 migration new <nama>` — jangan mengarang nama file.
- Commit setiap akhir task.

---

## Struktur file

```
supabase/
  config.toml                          # dari `supabase init`
  migrations/
    <ts>_ekstensi_dan_schema_privat.sql
    <ts>_pengguna_dan_shift.sql
    <ts>_bahan_dan_harga.sql
    <ts>_produk_dan_resep.sql
    <ts>_stok_gerakan.sql
    <ts>_kas.sql
    <ts>_transaksi.sql
    <ts>_harga_produk.sql
    <ts>_rpc_buat_transaksi.sql
    <ts>_rpc_pembelian_bean.sql
    <ts>_rpc_stok_manual.sql
    <ts>_rpc_kas.sql
    <ts>_rpc_batalkan_transaksi.sql
    <ts>_kunci_hak_akses.sql
  tests/
    00_ekstensi.sql
    01_pengguna_shift.sql
    02_bahan_harga.sql
    03_produk_resep.sql
    04_stok_gerakan.sql
    05_kas.sql
    06_transaksi.sql
    07_harga_produk.sql
    08_buat_transaksi.sql
    09_pembelian_bean.sql
    10_stok_manual.sql
    11_kas_rpc.sql
    12_batalkan_transaksi.sql
    13_hak_akses.sql
    14_tanpa_trigger.sql
    _bantu.sql                         # helper: bikin user uji + set JWT
```

Satu file migration per kelompok tabel yang berubah bersama. Test dipisah sejajar dengan migration-nya supaya kegagalan langsung menunjuk ke satu file.

---

### Task 1: Bootstrap stack lokal dan pgTAP

**Files:**
- Create: `supabase/config.toml` (dihasilkan CLI)
- Create: `supabase/migrations/<ts>_ekstensi_dan_schema_privat.sql`
- Create: `supabase/tests/00_ekstensi.sql`
- Modify: `.gitignore`

**Interfaces:**
- Consumes: —
- Produces: schema `privat` (kosong, terkunci); ekstensi `pgtap` di schema `extensions`

- [ ] **Step 1: Nyalakan Docker dan inisialisasi project Supabase**

```bash
sudo systemctl start docker
cd /data/Documents/website-toko-V2-main
npx supabase@2.117.0 init
npx supabase@2.117.0 start
```

Catat output `API URL`, `DB URL`, `anon key`. Stack lokal berjalan di `127.0.0.1:54321`.

- [ ] **Step 2: Tambahkan artefak lokal ke .gitignore**

```bash
cat >> .gitignore <<'EOF'

# Supabase lokal
supabase/.branches
supabase/.temp
supabase/.env
EOF
```

- [ ] **Step 3: Buat file migration pertama**

```bash
npx supabase@2.117.0 migration new ekstensi_dan_schema_privat
```

- [ ] **Step 4: Tulis migration**

Isi file `supabase/migrations/<ts>_ekstensi_dan_schema_privat.sql`:

```sql
-- Ekstensi pgtap dipakai hanya oleh test; ditempatkan di schema extensions
-- agar tidak mengotori public.
create extension if not exists pgtap with schema extensions;

-- Schema privat menampung helper SECURITY DEFINER.
-- Tidak diletakkan di public karena Postgres memberi EXECUTE ke PUBLIC
-- untuk setiap function baru, sehingga function SECURITY DEFINER di public
-- menjadi endpoint yang bisa dipanggil anon maupun authenticated.
create schema if not exists privat;

revoke all on schema privat from public;
revoke all on schema privat from anon;
revoke all on schema privat from authenticated;
```

- [ ] **Step 5: Tulis test yang gagal**

Isi `supabase/tests/00_ekstensi.sql`:

```sql
begin;
select plan(3);

select has_schema('privat', 'schema privat ada');

select ok(
  not has_schema_privilege('anon', 'privat', 'usage'),
  'anon tidak punya USAGE di schema privat'
);

select ok(
  not has_schema_privilege('authenticated', 'privat', 'usage'),
  'authenticated tidak punya USAGE di schema privat'
);

select * from finish();
rollback;
```

- [ ] **Step 6: Jalankan test dan pastikan gagal**

Urutannya penting: `db reset` menerapkan seluruh migration, jadi test harus dijalankan **sebelum** isi migration ditulis. Untuk task ini, jalankan Step 5 (tulis test) lalu Step 6 ini dulu, baru Step 4 (tulis migration).

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `schema privat ada` gagal, karena schema-nya belum dibuat.

Untuk task-task berikutnya urutan langkahnya sudah benar: test dulu, baru migration.

- [ ] **Step 7: Terapkan migration dan jalankan ulang**

```bash
npx supabase@2.117.0 db reset
npx supabase@2.117.0 test db
```

Expected: PASS, 3 test.

- [ ] **Step 8: Commit**

```bash
git add supabase/ .gitignore
git commit -m "feat(db): bootstrap supabase lokal + schema privat + pgtap"
```

---

### Task 2: Helper test dan tabel `pengguna` + `shift`

**Files:**
- Create: `supabase/migrations/<ts>_pengguna_dan_shift.sql`
- Create: `supabase/tests/_bantu.sql`
- Create: `supabase/tests/01_pengguna_shift.sql`

**Interfaces:**
- Consumes: schema `privat` (Task 1)
- Produces:
  - `public.pengguna(id uuid, nama text, peran text, aktif boolean)`
  - `public.shift(id bigint, dibuka_oleh uuid, dibuka_pada timestamptz, kas_awal numeric, ditutup_oleh uuid, ditutup_pada timestamptz, catatan text)`
  - `privat.peran_saya() returns text`
  - `privat.shift_terbuka() returns bigint`
  - Helper test: `tes_buat_pengguna(uuid, text, text) returns uuid`, `tes_jadi(uuid)`, `tes_jadi_anon()`

- [ ] **Step 1: Tulis helper test**

Isi `supabase/tests/_bantu.sql`. File ini dipanggil dari test lain lewat `\i`.

```sql
-- Membuat baris di auth.users + public.pengguna, mengembalikan id-nya.
create or replace function tes_buat_pengguna(p_id uuid, p_nama text, p_peran text)
returns uuid language plpgsql as $$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  values (p_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          p_nama || '@uji.local', '', now(), now(), now())
  on conflict (id) do nothing;

  insert into public.pengguna (id, nama, peran) values (p_id, p_nama, p_peran)
  on conflict (id) do update set peran = excluded.peran;

  return p_id;
end;
$$;

-- Berpura-pura menjadi user tertentu: set role + klaim JWT.
create or replace function tes_jadi(p_id uuid)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_id::text, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;

create or replace function tes_jadi_anon()
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
end;
$$;
```

- [ ] **Step 2: Tulis test yang gagal**

Isi `supabase/tests/01_pengguna_shift.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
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
```

- [ ] **Step 3: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `tabel pengguna ada` gagal.

- [ ] **Step 4: Tulis migration**

```bash
npx supabase@2.117.0 migration new pengguna_dan_shift
```

Isi filenya:

```sql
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
```

- [ ] **Step 5: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset
npx supabase@2.117.0 test db
```

Expected: PASS, 8 test di `01_pengguna_shift.sql`.

- [ ] **Step 6: Commit**

```bash
git add supabase/
git commit -m "feat(db): tabel pengguna & shift + helper peran di schema privat"
```

---

### Task 3: `bahan` dan `bahan_harga`

**Files:**
- Create: `supabase/migrations/<ts>_bahan_dan_harga.sql`
- Create: `supabase/tests/02_bahan_harga.sql`

**Interfaces:**
- Consumes: `privat.peran_saya()` (Task 2)
- Produces:
  - `public.bahan(id bigint, nama text, jenis text, satuan text, lacak_stok boolean, aktif boolean, kelompok text, roaster text, proses text, tgl_roast date, tgl_terima date, catatan text, dibuat_pada timestamptz)`
  - `public.bahan_harga(id bigint, bahan_id bigint, harga_satuan numeric(14,4), berlaku_dari date, catatan text, dibuat_pada timestamptz)`
  - `public.harga_bahan(p_bahan_id bigint, p_tanggal date default current_date) returns numeric`

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/02_bahan_harga.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(9);

select has_table('public', 'bahan', 'tabel bahan ada');
select has_table('public', 'bahan_harga', 'tabel bahan_harga ada');

-- bean wajib bersatuan gram dan dilacak stoknya
select throws_ok(
  $$ insert into public.bahan (nama, jenis, satuan, lacak_stok)
     values ('Gayo', 'bean', 'ml', true) $$,
  '23514', null, 'bean bersatuan selain gram ditolak'
);

select throws_ok(
  $$ insert into public.bahan (nama, jenis, satuan, lacak_stok)
     values ('Gayo', 'bean', 'gram', false) $$,
  '23514', null, 'bean tanpa lacak_stok ditolak'
);

select lives_ok(
  $$ insert into public.bahan (nama, jenis, satuan, lacak_stok, kelompok)
     values ('Gayo Lot Juni', 'bean', 'gram', true, 'Gayo') $$,
  'lot bean valid diterima'
);

-- harga per tanggal: ambil yang berlaku terakhir sebelum/pada tanggal
insert into public.bahan (id, nama, jenis, satuan, lacak_stok)
  overriding system value values (900, 'Susu UHT', 'non_bean', 'ml', false);

insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (900, 18.0000, '2026-01-01'),
  (900, 21.5000, '2026-06-01');

select is( public.harga_bahan(900, '2026-03-15'), 18.0000,
           'harga Maret memakai baris Januari' );
select is( public.harga_bahan(900, '2026-07-01'), 21.5000,
           'harga Juli memakai baris Juni' );
select is( public.harga_bahan(900, '2025-12-31'), null,
           'sebelum harga pertama mengembalikan null' );

-- satu bahan tidak boleh punya dua harga di tanggal yang sama
select throws_ok(
  $$ insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari)
     values (900, 25.0000, '2026-06-01') $$,
  '23505', null, 'harga ganda di tanggal sama ditolak'
);

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `tabel bahan ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new bahan_dan_harga
```

```sql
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
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 9 test di `02_bahan_harga.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): tabel bahan & bahan_harga + fungsi harga_bahan()"
```

---

### Task 4: `produk`, `resep_versi`, `resep_baris`

**Files:**
- Create: `supabase/migrations/<ts>_produk_dan_resep.sql`
- Create: `supabase/tests/03_produk_resep.sql`

**Interfaces:**
- Consumes: `public.bahan` (Task 3), `privat.peran_saya()` (Task 2)
- Produces:
  - `public.produk(id bigint, nama text, kategori text, aktif boolean, harga_mode text, harga_tetap numeric(12,2), margin numeric(5,4), pembulatan integer, biaya_lain numeric(12,2), dibuat_pada timestamptz)`
  - `public.resep_versi(id bigint, produk_id bigint, versi integer, berlaku_dari date, catatan text, dibuat_oleh uuid, dibuat_pada timestamptz)`
  - `public.resep_baris(id bigint, resep_versi_id bigint, peran text, bahan_id bigint, jumlah numeric(12,3))`
  - `public.resep_aktif(p_produk_id bigint, p_tanggal date default current_date) returns bigint`

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/03_produk_resep.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(8);

select has_table('public', 'produk', 'tabel produk ada');
select has_table('public', 'resep_versi', 'tabel resep_versi ada');
select has_table('public', 'resep_baris', 'tabel resep_baris ada');

-- harga_mode 'tetap' wajib punya harga_tetap
select throws_ok(
  $$ insert into public.produk (nama, kategori, harga_mode)
     values ('Buku A', 'buku', 'tetap') $$,
  '23514', null, 'harga_mode tetap tanpa harga_tetap ditolak'
);

insert into public.produk (id, nama, kategori) overriding system value
  values (800, 'V60', 'manual brew');
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (700, 800, 1, '2026-01-01');

-- slot bean wajib bahan_id null
select throws_ok(
  $$ insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
     values (700, 'bean', 1, 15) $$,
  '23514', null, 'baris peran=bean dengan bahan_id terisi ditolak'
);

-- baris tetap wajib bahan_id terisi
select throws_ok(
  $$ insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
     values (700, 'tetap', null, 1) $$,
  '23514', null, 'baris peran=tetap tanpa bahan_id ditolak'
);

-- hanya boleh satu slot bean per versi
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
  values (700, 'bean', null, 15);

select throws_ok(
  $$ insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
     values (700, 'bean', null, 18) $$,
  '23505', null, 'slot bean kedua ditolak'
);

-- resep_aktif memilih versi terakhir yang sudah berlaku
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (701, 800, 2, '2026-06-01');

select is( public.resep_aktif(800, '2026-03-01'), 700::bigint,
           'Maret memakai versi 1' );

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `tabel produk ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new produk_dan_resep
```

```sql
create table public.produk (
  id          bigint  generated always as identity primary key,
  nama        text    not null check (length(btrim(nama)) > 0),
  kategori    text    not null,
  aktif       boolean not null default true,
  harga_mode  text    not null default 'turunan' check (harga_mode in ('turunan','tetap')),
  harga_tetap numeric(12,2) check (harga_tetap is null or harga_tetap >= 0),
  margin      numeric(5,4)  not null default 0.30 check (margin >= 0),
  pembulatan  integer       not null default 1000 check (pembulatan > 0),
  biaya_lain  numeric(12,2) not null default 0 check (biaya_lain >= 0),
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
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 8 test di `03_produk_resep.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): produk + resep berversi dengan slot bean"
```

---

### Task 5: Ledger stok

**Files:**
- Create: `supabase/migrations/<ts>_stok_gerakan.sql`
- Create: `supabase/tests/04_stok_gerakan.sql`

**Interfaces:**
- Consumes: `public.bahan` (Task 3), `public.pengguna` (Task 2)
- Produces:
  - `public.stok_gerakan(id bigint, bahan_id bigint, jenis text, jumlah numeric(14,3), ref_tabel text, ref_id bigint, catatan text, dicatat_oleh uuid, terjadi_pada timestamptz)`
  - `public.v_stok_bahan(id bigint, nama text, satuan text, stok numeric)`
  - `privat.tolak_ubah_ledger()` — trigger function penolak UPDATE/DELETE

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/04_stok_gerakan.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(8);

select has_table('public', 'stok_gerakan', 'tabel stok_gerakan ada');
select has_view('public', 'v_stok_bahan', 'view v_stok_bahan ada');

insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (910, 'Gayo Lot Juni', 'bean', 'gram', true);

-- arah harus sesuai jenis
select throws_ok(
  $$ insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (910, 'beli', -100) $$,
  '23514', null, 'beli dengan jumlah negatif ditolak'
);
select throws_ok(
  $$ insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (910, 'waste', 100) $$,
  '23514', null, 'waste dengan jumlah positif ditolak'
);
select throws_ok(
  $$ insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (910, 'beli', 0) $$,
  '23514', null, 'jumlah nol ditolak'
);

-- saldo adalah hasil penjumlahan
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values
  (910, 'beli',   1000),
  (910, 'jual',    -18),
  (910, 'waste',   -36),
  (910, 'opname',  -12);

select is( (select stok from public.v_stok_bahan where id = 910), 934::numeric,
           'saldo = 1000 - 18 - 36 - 12' );

-- append-only: UPDATE dan DELETE ditolak di lapisan database
select throws_ok(
  $$ update public.stok_gerakan set jumlah = 999 where bahan_id = 910 $$,
  'P0001', null, 'UPDATE pada stok_gerakan ditolak'
);
select throws_ok(
  $$ delete from public.stok_gerakan where bahan_id = 910 $$,
  'P0001', null, 'DELETE pada stok_gerakan ditolak'
);

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `tabel stok_gerakan ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new stok_gerakan
```

```sql
create table public.stok_gerakan (
  id           bigint  generated always as identity primary key,
  bahan_id     bigint  not null references public.bahan(id) on delete restrict,
  jenis        text    not null check (jenis in
                 ('awal','beli','jual','opname','koreksi','waste','sample')),
  jumlah       numeric(14,3) not null check (jumlah <> 0),   -- + masuk, − keluar
  ref_tabel    text,
  ref_id       bigint,
  catatan      text,
  dicatat_oleh uuid    references public.pengguna(id) on delete restrict,
  terjadi_pada timestamptz not null default now(),

  constraint arah_sesuai_jenis check (
    (jenis in ('awal','beli')           and jumlah > 0) or
    (jenis in ('jual','waste','sample') and jumlah < 0) or
    (jenis in ('opname','koreksi'))
  )
);

create index stok_gerakan_bahan on public.stok_gerakan (bahan_id);
create index stok_gerakan_waktu on public.stok_gerakan (terjadi_pada desc);
create index stok_gerakan_ref   on public.stok_gerakan (ref_tabel, ref_id)
  where ref_tabel is not null;

-- Ledger bersifat append-only. Koreksi dilakukan dengan baris baru berjenis
-- 'koreksi', bukan dengan mengedit baris lama.
create function privat.tolak_ubah_ledger() returns trigger
language plpgsql security definer set search_path = privat, public, pg_temp as $$
begin
  raise exception 'Tabel % bersifat append-only. Gunakan baris koreksi, bukan % .',
    tg_table_name, tg_op using errcode = 'P0001';
end;
$$;

create trigger stok_gerakan_append_only
  before update or delete on public.stok_gerakan
  for each row execute function privat.tolak_ubah_ledger();

create view public.v_stok_bahan with (security_invoker = true) as
select b.id, b.nama, b.satuan, coalesce(sum(g.jumlah), 0) as stok
from public.bahan b
left join public.stok_gerakan g on g.bahan_id = b.id
where b.lacak_stok
group by b.id, b.nama, b.satuan;

alter table public.stok_gerakan enable row level security;

-- Sengaja TIDAK ada policy UPDATE maupun DELETE.
create policy stok_gerakan_baca on public.stok_gerakan
  for select to authenticated using ( true );

-- Kasir boleh mencatat opname/waste/sample; jenis lain hanya lewat RPC.
create policy stok_gerakan_catat_manual on public.stok_gerakan
  for insert to authenticated
  with check (
    privat.peran_saya() in ('owner','kasir')
    and jenis in ('opname','koreksi','waste','sample')
    and dicatat_oleh = (select auth.uid())
  );

grant select, insert on public.stok_gerakan to authenticated;
grant select on public.v_stok_bahan to authenticated;
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 8 test di `04_stok_gerakan.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): ledger stok append-only + view saldo"
```

---

### Task 6: Kas — wadah, kategori, ledger, tutup kasir

**Files:**
- Create: `supabase/migrations/<ts>_kas.sql`
- Create: `supabase/tests/05_kas.sql`

**Interfaces:**
- Consumes: `public.pengguna`, `public.shift` (Task 2); `privat.tolak_ubah_ledger()` (Task 5)
- Produces:
  - `public.kas_wadah(id bigint, nama text, jenis text, aktif boolean)`
  - `public.kas_kategori(kode text, nama text, tipe_akun text, arah text)` — terisi 14 baris seed
  - `public.kas_gerakan(id bigint, wadah_id bigint, kategori_kode text, jumlah numeric(14,2), ref_tabel text, ref_id bigint, pasangan_id bigint, catatan text, dicatat_oleh uuid, shift_id bigint, terjadi_pada timestamptz)`
  - `public.tutup_kasir(id bigint, tanggal date, wadah_id bigint, saldo_sistem numeric, saldo_fisik numeric, selisih numeric, catatan text, ditutup_oleh uuid)`
  - `public.v_saldo_kas(id bigint, nama text, jenis text, saldo numeric)`

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/05_kas.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(7);

select has_table('public', 'kas_wadah', 'tabel kas_wadah ada');
select has_table('public', 'kas_gerakan', 'tabel kas_gerakan ada');
select has_view('public', 'v_saldo_kas', 'view v_saldo_kas ada');

select is( (select count(*) from public.kas_kategori), 14::bigint,
           'seed kas_kategori berisi 14 baris' );

select is(
  (select tipe_akun from public.kas_kategori where kode = 'belanja_bahan'),
  'persediaan',
  'belanja_bahan bertipe persediaan, bukan beban'
);

insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (600, 'Laci', 'tunai');

insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah) values
  (600, 'saldo_awal',    500000),
  (600, 'penjualan',      75000),
  (600, 'belanja_bahan', -200000);

select is( (select saldo from public.v_saldo_kas where id = 600), 375000::numeric,
           'saldo = 500000 + 75000 - 200000' );

select throws_ok(
  $$ update public.kas_gerakan set jumlah = 1 where wadah_id = 600 $$,
  'P0001', null, 'UPDATE pada kas_gerakan ditolak'
);

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `tabel kas_wadah ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new kas
```

```sql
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

grant select on public.v_saldo_kas to authenticated;
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 7 test di `05_kas.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): kas wadah, kategori berjenis akun, ledger kas, tutup kasir"
```

---

### Task 7: `transaksi` dan `transaksi_item`

**Files:**
- Create: `supabase/migrations/<ts>_transaksi.sql`
- Create: `supabase/tests/06_transaksi.sql`

**Interfaces:**
- Consumes: `public.kas_wadah` (Task 6), `public.produk`/`public.resep_versi` (Task 4), `public.bahan` (Task 3), `public.shift`/`public.pengguna` (Task 2)
- Produces:
  - `public.transaksi(id bigint, nomor text, shift_id bigint, wadah_id bigint, total numeric(14,2), catatan text, dicatat_oleh uuid, client_request_id uuid, terjadi_pada timestamptz, dibatalkan_pada timestamptz, dibatalkan_oleh uuid, alasan_batal text)`
  - `public.transaksi_item(...)` dengan kolom generated `total` dan `laba`
  - `public.nomor_transaksi() returns text`

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/06_transaksi.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(6);

select has_table('public', 'transaksi', 'tabel transaksi ada');
select has_table('public', 'transaksi_item', 'tabel transaksi_item ada');

select hasnt_column('public', 'transaksi', 'payment_method',
  'tidak ada kolom payment_method — wadah kas yang menentukan metode bayar');

-- nomor unik dan berformat
select matches( public.nomor_transaksi(), '^TRX-\d{8}-\d{6}$',
                'nomor transaksi berformat TRX-YYYYMMDD-NNNNNN' );
select isnt( public.nomor_transaksi(), public.nomor_transaksi(),
             'dua pemanggilan menghasilkan nomor berbeda' );

-- kolom generated menghitung sendiri
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (601, 'Laci', 'tunai');
insert into public.produk (id, nama, kategori) overriding system value
  values (801, 'V60', 'manual brew');
insert into public.transaksi (id, nomor, wadah_id, total) overriding system value
  values (500, 'TRX-20260908-000001', 601, 12000);
insert into public.transaksi_item
  (transaksi_id, produk_id, nama_snapshot, qty, harga_satuan, hpp_satuan)
  values (500, 801, 'V60', 2, 6000, 3875);

select results_eq(
  $$ select total, laba from public.transaksi_item where transaksi_id = 500 $$,
  $$ values (12000::numeric(14,2), 4250::numeric(14,2)) $$,
  'total = harga × qty dan laba = (harga − hpp) × qty'
);

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `tabel transaksi ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new transaksi
```

```sql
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

create table public.transaksi_item (
  id             bigint  generated always as identity primary key,
  transaksi_id   bigint  not null references public.transaksi(id)   on delete restrict,
  produk_id      bigint  not null references public.produk(id)      on delete restrict,
  resep_versi_id bigint  references public.resep_versi(id)          on delete restrict,
  bahan_bean_id  bigint  references public.bahan(id)                on delete restrict,
  nama_snapshot  text    not null,
  bean_snapshot  text,
  qty            integer not null check (qty > 0),
  harga_satuan   numeric(12,2) not null check (harga_satuan >= 0),
  hpp_satuan     numeric(12,2) not null check (hpp_satuan >= 0),
  total          numeric(14,2) generated always as (harga_satuan * qty) stored,
  laba           numeric(14,2) generated always as ((harga_satuan - hpp_satuan) * qty) stored
);

create index transaksi_item_transaksi on public.transaksi_item (transaksi_id);
create index transaksi_item_produk    on public.transaksi_item (produk_id);

revoke execute on function public.nomor_transaksi() from public;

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
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 6 test di `06_transaksi.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): transaksi & transaksi_item, nomor dari sequence"
```

---

### Task 8: Perhitungan HPP dan view harga

**Files:**
- Create: `supabase/migrations/<ts>_harga_produk.sql`
- Create: `supabase/tests/07_harga_produk.sql`

**Interfaces:**
- Consumes: `public.harga_bahan()` (Task 3), `public.resep_aktif()` (Task 4), `public.v_stok_bahan` (Task 5)
- Produces:
  - `public.hitung_hpp(p_produk_id bigint, p_bahan_bean_id bigint, p_tanggal date default current_date) returns numeric`
  - `public.hitung_harga_jual(p_produk_id bigint, p_hpp numeric) returns numeric`
  - `public.v_harga_produk(produk_id bigint, produk_nama text, bahan_bean_id bigint, bean_nama text, hpp numeric, harga_jual numeric)`

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/07_harga_produk.sql`. Angka fixture diambil dari contoh di spec §4.4.

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(5);

select has_function('public', 'hitung_hpp', 'hitung_hpp() ada');
select has_view('public', 'v_harga_produk', 'view v_harga_produk ada');

-- Bahan: lot bean 145.000/kg = 145/gram; filter 500/pcs; cup 1.200/pcs
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value values
  (920, 'Gayo Lot Juni', 'bean',     'gram', true),
  (921, 'Kertas filter', 'non_bean', 'pcs',  false),
  (922, 'Cup + lid',     'non_bean', 'pcs',  false);

insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (920, 145.0000, '2026-01-01'),
  (921, 500.0000, '2026-01-01'),
  (922, 1200.0000, '2026-01-01');

insert into public.produk (id, nama, kategori, margin, pembulatan) overriding system value
  values (810, 'V60', 'manual brew', 0.30, 1000);

insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (710, 810, 1, '2026-01-01');

insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (710, 'bean',  null, 15),
  (710, 'tetap', 921,  1),
  (710, 'tetap', 922,  1);

-- 15 × 145 + 500 + 1200 = 3875
select is( public.hitung_hpp(810, 920, '2026-03-01'), 3875::numeric,
           'HPP V60 dengan lot Gayo = 3875' );

-- ceil(3875 × 1.3 / 1000) × 1000 = ceil(5.0375) × 1000 = 6000
select is( public.hitung_harga_jual(810, 3875), 6000::numeric,
           'harga jual = 6000' );

-- lot hanya muncul di v_harga_produk kalau stoknya masih ada
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (920, 'beli', 1000);

select is(
  (select harga_jual from public.v_harga_produk
   where produk_id = 810 and bahan_bean_id = 920),
  6000::numeric,
  'v_harga_produk menampilkan harga untuk lot yang masih bersisa'
);

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `hitung_hpp() ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new harga_produk
```

```sql
-- HPP = biaya_lain + Σ(baris tetap) + (slot bean × harga lot yang dipilih).
-- Rumus ini HANYA ada di SQL; tidak diduplikasi ke TypeScript.
create function public.hitung_hpp(
  p_produk_id     bigint,
  p_bahan_bean_id bigint,
  p_tanggal       date default current_date
) returns numeric
language sql stable security invoker set search_path = public, pg_temp as $$
  select
    p.biaya_lain
    + coalesce((
        select sum(rb.jumlah * public.harga_bahan(rb.bahan_id, p_tanggal))
        from public.resep_baris rb
        where rb.resep_versi_id = public.resep_aktif(p_produk_id, p_tanggal)
          and rb.peran = 'tetap'
      ), 0)
    + coalesce((
        select rb.jumlah * public.harga_bahan(p_bahan_bean_id, p_tanggal)
        from public.resep_baris rb
        where rb.resep_versi_id = public.resep_aktif(p_produk_id, p_tanggal)
          and rb.peran = 'bean'
          and p_bahan_bean_id is not null
      ), 0)
  from public.produk p
  where p.id = p_produk_id
$$;

create function public.hitung_harga_jual(p_produk_id bigint, p_hpp numeric)
returns numeric
language sql stable security invoker set search_path = public, pg_temp as $$
  select case
    when p.harga_mode = 'tetap' then p.harga_tetap
    else ceil(p_hpp * (1 + p.margin) / p.pembulatan) * p.pembulatan
  end
  from public.produk p
  where p.id = p_produk_id
$$;

-- Papan menu: satu baris per pasangan produk × lot bean yang masih bersisa,
-- plus satu baris ber-bahan_bean_id NULL untuk produk tanpa slot bean.
create view public.v_harga_produk with (security_invoker = true) as
with slot as (
  select p.id as produk_id, p.nama as produk_nama,
         exists (
           select 1 from public.resep_baris rb
           where rb.resep_versi_id = public.resep_aktif(p.id) and rb.peran = 'bean'
         ) as pakai_bean
  from public.produk p
  where p.aktif
),
lot as (
  select b.id, b.nama
  from public.bahan b
  join public.v_stok_bahan v on v.id = b.id
  where b.jenis = 'bean' and b.aktif and v.stok > 0
)
select s.produk_id, s.produk_nama,
       l.id   as bahan_bean_id,
       l.nama as bean_nama,
       public.hitung_hpp(s.produk_id, l.id) as hpp,
       public.hitung_harga_jual(s.produk_id, public.hitung_hpp(s.produk_id, l.id)) as harga_jual
from slot s
join lot l on s.pakai_bean
union all
select s.produk_id, s.produk_nama,
       null::bigint, null::text,
       public.hitung_hpp(s.produk_id, null) as hpp,
       public.hitung_harga_jual(s.produk_id, public.hitung_hpp(s.produk_id, null)) as harga_jual
from slot s
where not s.pakai_bean;

revoke execute on function public.hitung_hpp(bigint, bigint, date)   from public;
revoke execute on function public.hitung_harga_jual(bigint, numeric) from public;
grant  execute on function public.hitung_hpp(bigint, bigint, date)   to authenticated;
grant  execute on function public.hitung_harga_jual(bigint, numeric) to authenticated;
grant  select  on public.v_harga_produk to authenticated;
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 5 test di `07_harga_produk.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): hitung HPP & harga jual di SQL + view papan menu"
```

---

### Task 9: RPC `buat_transaksi` — jalur tunggal penjualan

**Files:**
- Create: `supabase/migrations/<ts>_rpc_buat_transaksi.sql`
- Create: `supabase/tests/08_buat_transaksi.sql`

**Interfaces:**
- Consumes: seluruh tabel Task 2–8
- Produces: `public.buat_transaksi(p_items jsonb, p_wadah_id bigint, p_client_request_id uuid default null, p_catatan text default null) returns jsonb`

`p_items` berbentuk:

```json
[{ "produk_id": 810, "bahan_bean_id": 920, "qty": 2 }]
```

Harga dan HPP **tidak** diterima dari client; keduanya dihitung di dalam function.

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/08_buat_transaksi.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(6);

select has_function('public', 'buat_transaksi', 'buat_transaksi() ada');

select tes_buat_pengguna('33333333-3333-3333-3333-333333333333', 'owner', 'owner');
insert into public.shift (dibuka_oleh, kas_awal)
  values ('33333333-3333-3333-3333-333333333333', 0);

insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (602, 'Laci', 'tunai');

insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value values
  (930, 'Gayo Lot Juni', 'bean',     'gram', true),
  (931, 'Cup + lid',     'non_bean', 'pcs',  false);
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (930, 145.0000,  current_date - 30),
  (931, 1200.0000, current_date - 30);
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (930, 'beli', 1000);

insert into public.produk (id, nama, kategori, margin, pembulatan) overriding system value
  values (820, 'V60', 'manual brew', 0.30, 1000);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (720, 820, 1, current_date - 30);
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (720, 'bean',  null, 15),
  (720, 'tetap', 931,  1);

select tes_jadi('33333333-3333-3333-3333-333333333333');

select lives_ok(
  $$ select public.buat_transaksi(
       '[{"produk_id":820,"bahan_bean_id":930,"qty":2}]'::jsonb, 602) $$,
  'transaksi berhasil dibuat'
);

reset role;

-- INTI: satu penjualan = TEPAT SATU baris stok_gerakan per bahan yang dilacak.
-- Test ini yang mengunci bug potong-dobel agar tidak bisa lahir kembali.
select is(
  (select count(*) from public.stok_gerakan
   where bahan_id = 930 and jenis = 'jual')::int,
  1,
  'satu penjualan menghasilkan tepat satu baris stok_gerakan jual'
);

select is(
  (select jumlah from public.stok_gerakan where bahan_id = 930 and jenis = 'jual'),
  -30::numeric,
  'gram terpotong = 15 × 2 = 30, bukan 60'
);

-- uang masuk ke wadah
select is(
  (select saldo from public.v_saldo_kas where id = 602),
  12000::numeric,
  'kas bertambah sebesar total transaksi'
);

-- idempotency
select tes_jadi('33333333-3333-3333-3333-333333333333');
select public.buat_transaksi('[{"produk_id":820,"bahan_bean_id":930,"qty":1}]'::jsonb,
                             602, '44444444-4444-4444-4444-444444444444');
select public.buat_transaksi('[{"produk_id":820,"bahan_bean_id":930,"qty":1}]'::jsonb,
                             602, '44444444-4444-4444-4444-444444444444');
reset role;

select is(
  (select count(*) from public.transaksi
   where client_request_id = '44444444-4444-4444-4444-444444444444')::int,
  1,
  'client_request_id yang sama dua kali hanya menghasilkan satu transaksi'
);

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `buat_transaksi() ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new rpc_buat_transaksi
```

```sql
create function public.buat_transaksi(
  p_items             jsonb,
  p_wadah_id          bigint,
  p_client_request_id uuid default null,
  p_catatan           text default null
) returns jsonb
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid       uuid    := (select auth.uid());
  v_shift     bigint;
  v_trx       public.transaksi%rowtype;
  v_item      jsonb;
  v_produk    public.produk%rowtype;
  v_versi     bigint;
  v_bean      bigint;
  v_qty       integer;
  v_hpp       numeric;
  v_harga     numeric;
  v_total     numeric := 0;
  v_item_id   bigint;
  v_baris     record;
  v_bean_nama text;
begin
  if v_uid is null then
    raise exception 'Harus login' using errcode = '42501';
  end if;

  -- 0. Idempotency
  if p_client_request_id is not null then
    select * into v_trx from public.transaksi
    where client_request_id = p_client_request_id;
    if found then
      return to_jsonb(v_trx);
    end if;
  end if;

  -- 1. Shift wajib terbuka
  v_shift := privat.shift_terbuka();
  if v_shift is null then
    raise exception 'Belum ada shift yang dibuka' using errcode = 'P0002';
  end if;

  -- 2. Header
  insert into public.transaksi (nomor, shift_id, wadah_id, total, catatan, dicatat_oleh,
                                client_request_id)
  values (public.nomor_transaksi(), v_shift, p_wadah_id, 0, p_catatan, v_uid,
          p_client_request_id)
  returning * into v_trx;

  -- 3. Per item
  for v_item in select * from jsonb_array_elements(p_items)
  loop
    v_bean := nullif(v_item ->> 'bahan_bean_id', '')::bigint;
    v_qty  := (v_item ->> 'qty')::integer;

    select * into v_produk from public.produk where id = (v_item ->> 'produk_id')::bigint;
    if not found then
      raise exception 'Produk % tidak ditemukan', v_item ->> 'produk_id'
        using errcode = 'P0003';
    end if;

    v_versi := public.resep_aktif(v_produk.id, v_trx.terjadi_pada::date);

    -- Harga dan HPP DIHITUNG DI SERVER, tidak diterima dari client.
    v_hpp   := public.hitung_hpp(v_produk.id, v_bean, v_trx.terjadi_pada::date);
    v_harga := public.hitung_harga_jual(v_produk.id, v_hpp);

    select nama into v_bean_nama from public.bahan where id = v_bean;

    insert into public.transaksi_item
      (transaksi_id, produk_id, resep_versi_id, bahan_bean_id, nama_snapshot,
       bean_snapshot, qty, harga_satuan, hpp_satuan)
    values (v_trx.id, v_produk.id, v_versi, v_bean, v_produk.nama,
            v_bean_nama, v_qty, v_harga, v_hpp)
    returning id into v_item_id;

    v_total := v_total + (v_harga * v_qty);

    -- Potong stok untuk tiap baris resep yang bahannya dilacak.
    -- Ini SATU-SATUNYA tempat stok_gerakan jenis 'jual' ditulis.
    for v_baris in
      select rb.peran, coalesce(rb.bahan_id, v_bean) as bahan_id, rb.jumlah
      from public.resep_baris rb
      join public.bahan b on b.id = coalesce(rb.bahan_id, v_bean)
      where rb.resep_versi_id = v_versi and b.lacak_stok
    loop
      insert into public.stok_gerakan
        (bahan_id, jenis, jumlah, ref_tabel, ref_id, dicatat_oleh, terjadi_pada)
      values (v_baris.bahan_id, 'jual', -(v_baris.jumlah * v_qty),
              'transaksi_item', v_item_id, v_uid, v_trx.terjadi_pada);
    end loop;
  end loop;

  -- 4. Total dan uang masuk
  update public.transaksi set total = v_total where id = v_trx.id returning * into v_trx;

  insert into public.kas_gerakan
    (wadah_id, kategori_kode, jumlah, ref_tabel, ref_id, dicatat_oleh, shift_id, terjadi_pada)
  values (p_wadah_id, 'penjualan', v_total, 'transaksi', v_trx.id, v_uid, v_shift,
          v_trx.terjadi_pada);

  return to_jsonb(v_trx);
end;
$$;

revoke execute on function
  public.buat_transaksi(jsonb, bigint, uuid, text) from public;
grant execute on function
  public.buat_transaksi(jsonb, bigint, uuid, text) to authenticated;
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 6 test di `08_buat_transaksi.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): RPC buat_transaksi sebagai jalur tunggal penjualan"
```

---

### Task 10: RPC `catat_pembelian_bean`

**Files:**
- Create: `supabase/migrations/<ts>_rpc_pembelian_bean.sql`
- Create: `supabase/tests/09_pembelian_bean.sql`

**Interfaces:**
- Consumes: `public.bahan`, `public.bahan_harga`, `public.stok_gerakan`, `public.kas_gerakan`
- Produces: `public.catat_pembelian_bean(p_nama text, p_roaster text, p_proses text, p_tgl_roast date, p_gram numeric, p_harga_total numeric, p_wadah_id bigint, p_kelompok text default null) returns bigint`

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/09_pembelian_bean.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(5);

select has_function('public', 'catat_pembelian_bean', 'catat_pembelian_bean() ada');

select tes_buat_pengguna('55555555-5555-5555-5555-555555555555', 'owner', 'owner');
insert into public.shift (dibuka_oleh) values ('55555555-5555-5555-5555-555555555555');
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (603, 'Laci', 'tunai');
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah)
  values (603, 'saldo_awal', 1000000);

select tes_jadi('55555555-5555-5555-5555-555555555555');
select public.catat_pembelian_bean('Gayo Lot Juli', 'Koeslan', 'natural',
                                   current_date - 7, 1000, 145000, 603, 'Gayo')
  as lot_id \gset
reset role;

select is( (select harga_satuan from public.bahan_harga where bahan_id = :lot_id),
           145.0000::numeric, 'harga per gram = 145000 / 1000' );

select is( (select stok from public.v_stok_bahan where id = :lot_id),
           1000::numeric, 'stok awal lot = 1000 gram' );

select is( (select saldo from public.v_saldo_kas where id = 603),
           855000::numeric, 'kas berkurang 145000' );

select is(
  (select kategori_kode from public.kas_gerakan
   where wadah_id = 603 and jumlah = -145000),
  'belanja_bahan',
  'pengeluaran berkategori belanja_bahan (tipe persediaan, bukan beban)'
);

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `catat_pembelian_bean() ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new rpc_pembelian_bean
```

```sql
-- Beli bean adalah satu kejadian yang sekaligus stok dan uang.
-- Keempat penulisan di bawah terjadi dalam satu transaksi database.
create function public.catat_pembelian_bean(
  p_nama        text,
  p_roaster     text,
  p_proses      text,
  p_tgl_roast   date,
  p_gram        numeric,
  p_harga_total numeric,
  p_wadah_id    bigint,
  p_kelompok    text default null
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid   uuid := (select auth.uid());
  v_lot   bigint;
  v_shift bigint := privat.shift_terbuka();
begin
  if privat.peran_saya() <> 'owner' then
    raise exception 'Hanya owner yang boleh mencatat pembelian' using errcode = '42501';
  end if;
  if p_gram <= 0 then
    raise exception 'Gram harus lebih dari nol' using errcode = 'P0004';
  end if;

  insert into public.bahan (nama, jenis, satuan, lacak_stok, kelompok,
                            roaster, proses, tgl_roast, tgl_terima)
  values (p_nama, 'bean', 'gram', true, p_kelompok,
          p_roaster, p_proses, p_tgl_roast, current_date)
  returning id into v_lot;

  insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari, catatan)
  values (v_lot, p_harga_total / p_gram, current_date,
          format('Pembelian %s gram seharga %s', p_gram, p_harga_total));

  insert into public.stok_gerakan (bahan_id, jenis, jumlah, ref_tabel, ref_id, dicatat_oleh)
  values (v_lot, 'beli', p_gram, 'bahan', v_lot, v_uid);

  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, ref_tabel, ref_id,
                                  dicatat_oleh, shift_id, catatan)
  values (p_wadah_id, 'belanja_bahan', -p_harga_total, 'bahan', v_lot, v_uid, v_shift,
          format('Beli %s', p_nama));

  return v_lot;
end;
$$;

revoke execute on function
  public.catat_pembelian_bean(text, text, text, date, numeric, numeric, bigint, text)
  from public;
grant execute on function
  public.catat_pembelian_bean(text, text, text, date, numeric, numeric, bigint, text)
  to authenticated;
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 5 test di `09_pembelian_bean.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): RPC pembelian bean — lot, harga, stok, kas sekaligus"
```

---

### Task 11: RPC stok manual — opname, waste, sample

**Files:**
- Create: `supabase/migrations/<ts>_rpc_stok_manual.sql`
- Create: `supabase/tests/10_stok_manual.sql`

**Interfaces:**
- Consumes: `public.v_stok_bahan`, `public.stok_gerakan`
- Produces:
  - `public.catat_opname(p_bahan_id bigint, p_jumlah_fisik numeric, p_catatan text default null) returns numeric` — mengembalikan selisih
  - `public.catat_keluar_stok(p_bahan_id bigint, p_jumlah numeric, p_jenis text, p_catatan text default null) returns bigint`

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/10_stok_manual.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(5);

select has_function('public', 'catat_opname', 'catat_opname() ada');
select has_function('public', 'catat_keluar_stok', 'catat_keluar_stok() ada');

select tes_buat_pengguna('66666666-6666-6666-6666-666666666666', 'kasir', 'kasir');
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (940, 'Gayo Lot Juni', 'bean', 'gram', true);
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (940, 'beli', 1000);

select tes_jadi('66666666-6666-6666-6666-666666666666');
select public.catat_keluar_stok(940, 36, 'waste', 'dial-in pagi');
select public.catat_opname(940, 940, 'timbang 8 Sep');
reset role;

-- 1000 − 36 = 964 menurut sistem; fisik 940 → selisih −24
select is( (select stok from public.v_stok_bahan where id = 940), 940::numeric,
           'setelah opname, stok sistem = hasil timbang fisik' );

select is(
  (select jumlah from public.stok_gerakan where bahan_id = 940 and jenis = 'opname'),
  -24::numeric,
  'selisih opname tercatat sebagai −24'
);

-- jenis di luar daftar ditolak
select tes_jadi('66666666-6666-6666-6666-666666666666');
select throws_ok(
  $$ select public.catat_keluar_stok(940, 10, 'jual', 'curang') $$,
  'P0005', null, 'jenis jual tidak boleh lewat catat_keluar_stok'
);
reset role;

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `catat_opname() ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new rpc_stok_manual
```

```sql
-- Opname menulis SELISIH terhadap saldo sistem, bukan menimpa saldo.
create function public.catat_opname(
  p_bahan_id     bigint,
  p_jumlah_fisik numeric,
  p_catatan      text default null
) returns numeric
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid     uuid := (select auth.uid());
  v_sistem  numeric;
  v_selisih numeric;
begin
  if privat.peran_saya() is null then
    raise exception 'Harus login' using errcode = '42501';
  end if;

  select stok into v_sistem from public.v_stok_bahan where id = p_bahan_id;
  if v_sistem is null then
    raise exception 'Bahan % tidak dilacak stoknya', p_bahan_id using errcode = 'P0006';
  end if;

  v_selisih := p_jumlah_fisik - v_sistem;
  if v_selisih = 0 then
    return 0;
  end if;

  insert into public.stok_gerakan (bahan_id, jenis, jumlah, catatan, dicatat_oleh)
  values (p_bahan_id, 'opname', v_selisih, p_catatan, v_uid);

  return v_selisih;
end;
$$;

-- Keluar stok yang bukan penjualan: waste, sample, koreksi.
create function public.catat_keluar_stok(
  p_bahan_id bigint,
  p_jumlah   numeric,
  p_jenis    text,
  p_catatan  text default null
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid uuid := (select auth.uid());
  v_id  bigint;
begin
  if privat.peran_saya() is null then
    raise exception 'Harus login' using errcode = '42501';
  end if;
  if p_jenis not in ('waste','sample') then
    raise exception 'Jenis % tidak boleh lewat catat_keluar_stok', p_jenis
      using errcode = 'P0005';
  end if;
  if p_jumlah <= 0 then
    raise exception 'Jumlah harus positif; arah keluar ditentukan sistem'
      using errcode = 'P0004';
  end if;

  insert into public.stok_gerakan (bahan_id, jenis, jumlah, catatan, dicatat_oleh)
  values (p_bahan_id, p_jenis, -p_jumlah, p_catatan, v_uid)
  returning id into v_id;

  return v_id;
end;
$$;

revoke execute on function public.catat_opname(bigint, numeric, text) from public;
revoke execute on function public.catat_keluar_stok(bigint, numeric, text, text) from public;
grant  execute on function public.catat_opname(bigint, numeric, text) to authenticated;
grant  execute on function public.catat_keluar_stok(bigint, numeric, text, text) to authenticated;
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 5 test di `10_stok_manual.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): RPC opname & keluar stok (waste/sample)"
```

---

### Task 12: RPC kas — transfer dan tutup kasir

**Files:**
- Create: `supabase/migrations/<ts>_rpc_kas.sql`
- Create: `supabase/tests/11_kas_rpc.sql`

**Interfaces:**
- Consumes: `public.kas_gerakan`, `public.v_saldo_kas`, `public.tutup_kasir`
- Produces:
  - `public.transfer_kas(p_dari bigint, p_ke bigint, p_jumlah numeric, p_catatan text default null) returns bigint`
  - `public.tutup_kasir_harian(p_tanggal date, p_wadah_id bigint, p_saldo_fisik numeric, p_catatan text default null) returns numeric`
  - `public.catat_kas(p_wadah_id bigint, p_kategori text, p_jumlah numeric, p_catatan text default null) returns bigint`

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/11_kas_rpc.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(6);

select has_function('public', 'transfer_kas', 'transfer_kas() ada');
select has_function('public', 'tutup_kasir_harian', 'tutup_kasir_harian() ada');

select tes_buat_pengguna('77777777-7777-7777-7777-777777777777', 'owner', 'owner');
insert into public.shift (dibuka_oleh) values ('77777777-7777-7777-7777-777777777777');
insert into public.kas_wadah (id, nama, jenis) overriding system value values
  (604, 'Laci', 'tunai'),
  (605, 'BCA',  'bank');
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah)
  values (604, 'saldo_awal', 1000000);

select tes_jadi('77777777-7777-7777-7777-777777777777');
select public.transfer_kas(604, 605, 400000, 'setor ke bank');

select is( (select saldo from public.v_saldo_kas where id = 604), 600000::numeric,
           'wadah asal berkurang' );
select is( (select saldo from public.v_saldo_kas where id = 605), 400000::numeric,
           'wadah tujuan bertambah' );
select is( (select count(*) from public.kas_gerakan
            where kategori_kode = 'transfer' and pasangan_id is not null)::int,
           1, 'kedua baris transfer saling menunjuk lewat pasangan_id' );

-- tutup kasir: fisik 595.000, sistem 600.000 → selisih −5.000
select public.tutup_kasir_harian(current_date, 604, 595000, 'kurang 5rb');
reset role;

select is( (select selisih from public.tutup_kasir where wadah_id = 604),
           -5000::numeric, 'selisih tercatat −5000' );

select is( (select saldo from public.v_saldo_kas where id = 604), 595000::numeric,
           'setelah tutup, saldo sistem sama dengan hasil hitung fisik' );

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `transfer_kas() ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new rpc_kas
```

```sql
-- Pencatatan kas biasa: sewa, listrik, modal, prive, dll.
create function public.catat_kas(
  p_wadah_id bigint,
  p_kategori text,
  p_jumlah   numeric,
  p_catatan  text default null
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid  uuid := (select auth.uid());
  v_arah text;
  v_id   bigint;
begin
  if privat.peran_saya() <> 'owner' then
    raise exception 'Hanya owner yang boleh mencatat kas' using errcode = '42501';
  end if;

  select arah into v_arah from public.kas_kategori where kode = p_kategori;
  if v_arah is null then
    raise exception 'Kategori % tidak dikenal', p_kategori using errcode = 'P0007';
  end if;
  if p_kategori = 'transfer' then
    raise exception 'Transfer harus lewat transfer_kas()' using errcode = 'P0008';
  end if;
  if p_jumlah <= 0 then
    raise exception 'Jumlah harus positif; arah ditentukan kategori'
      using errcode = 'P0004';
  end if;

  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, catatan,
                                  dicatat_oleh, shift_id)
  values (p_wadah_id, p_kategori,
          case when v_arah = 'keluar' then -p_jumlah else p_jumlah end,
          p_catatan, v_uid, privat.shift_terbuka())
  returning id into v_id;

  return v_id;
end;
$$;

-- Transfer selalu dua baris berpasangan, jumlah berlawanan, total nol.
create function public.transfer_kas(
  p_dari    bigint,
  p_ke      bigint,
  p_jumlah  numeric,
  p_catatan text default null
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid   uuid := (select auth.uid());
  v_shift bigint := privat.shift_terbuka();
  v_keluar bigint;
  v_masuk  bigint;
begin
  if privat.peran_saya() <> 'owner' then
    raise exception 'Hanya owner yang boleh memindahkan kas' using errcode = '42501';
  end if;
  if p_dari = p_ke then
    raise exception 'Wadah asal dan tujuan tidak boleh sama' using errcode = 'P0009';
  end if;
  if p_jumlah <= 0 then
    raise exception 'Jumlah harus positif' using errcode = 'P0004';
  end if;

  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, catatan,
                                  dicatat_oleh, shift_id)
  values (p_dari, 'transfer', -p_jumlah, p_catatan, v_uid, v_shift)
  returning id into v_keluar;

  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, catatan,
                                  dicatat_oleh, shift_id, pasangan_id)
  values (p_ke, 'transfer', p_jumlah, p_catatan, v_uid, v_shift, v_keluar)
  returning id into v_masuk;

  return v_masuk;
end;
$$;

-- Setelah tutup, saldo sistem SELALU sama dengan hasil hitung fisik.
-- Selisihnya tidak lenyap: tercatat sebagai kas_gerakan berkategori selisih_kas.
create function public.tutup_kasir_harian(
  p_tanggal     date,
  p_wadah_id    bigint,
  p_saldo_fisik numeric,
  p_catatan     text default null
) returns numeric
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid     uuid := (select auth.uid());
  v_sistem  numeric;
  v_selisih numeric;
begin
  if privat.peran_saya() is null then
    raise exception 'Harus login' using errcode = '42501';
  end if;

  select saldo into v_sistem from public.v_saldo_kas where id = p_wadah_id;
  if v_sistem is null then
    raise exception 'Wadah % tidak ditemukan', p_wadah_id using errcode = 'P0010';
  end if;

  v_selisih := p_saldo_fisik - v_sistem;

  insert into public.tutup_kasir (tanggal, wadah_id, saldo_sistem, saldo_fisik,
                                  catatan, ditutup_oleh)
  values (p_tanggal, p_wadah_id, v_sistem, p_saldo_fisik, p_catatan, v_uid);

  if v_selisih <> 0 then
    insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, ref_tabel,
                                    catatan, dicatat_oleh, shift_id)
    values (p_wadah_id, 'selisih_kas', v_selisih, 'tutup_kasir',
            coalesce(p_catatan, 'Selisih tutup kasir'), v_uid, privat.shift_terbuka());
  end if;

  return v_selisih;
end;
$$;

revoke execute on function public.catat_kas(bigint, text, numeric, text) from public;
revoke execute on function public.transfer_kas(bigint, bigint, numeric, text) from public;
revoke execute on function public.tutup_kasir_harian(date, bigint, numeric, text) from public;
grant  execute on function public.catat_kas(bigint, text, numeric, text) to authenticated;
grant  execute on function public.transfer_kas(bigint, bigint, numeric, text) to authenticated;
grant  execute on function public.tutup_kasir_harian(date, bigint, numeric, text) to authenticated;
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 6 test di `11_kas_rpc.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): RPC catat kas, transfer berpasangan, tutup kasir harian"
```

---

### Task 13: RPC `batalkan_transaksi`

**Files:**
- Create: `supabase/migrations/<ts>_rpc_batalkan_transaksi.sql`
- Create: `supabase/tests/12_batalkan_transaksi.sql`

**Interfaces:**
- Consumes: `public.transaksi`, `public.transaksi_item`, `public.stok_gerakan`, `public.kas_gerakan`
- Produces: `public.batalkan_transaksi(p_transaksi_id bigint, p_alasan text) returns void`

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/12_batalkan_transaksi.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(5);

select has_function('public', 'batalkan_transaksi', 'batalkan_transaksi() ada');

select tes_buat_pengguna('88888888-8888-8888-8888-888888888888', 'owner', 'owner');
insert into public.shift (dibuka_oleh) values ('88888888-8888-8888-8888-888888888888');
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (606, 'Laci', 'tunai');
insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (950, 'Gayo Lot Juni', 'bean', 'gram', true);
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari)
  values (950, 145.0000, current_date - 30);
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (950, 'beli', 1000);
insert into public.produk (id, nama, kategori) overriding system value
  values (830, 'V60', 'manual brew');
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (730, 830, 1, current_date - 30);
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
  values (730, 'bean', null, 15);

select tes_jadi('88888888-8888-8888-8888-888888888888');
select (public.buat_transaksi('[{"produk_id":830,"bahan_bean_id":950,"qty":2}]'::jsonb,
        606) ->> 'id')::bigint as trx \gset
select public.batalkan_transaksi(:trx, 'salah input');
reset role;

select isnt( (select dibatalkan_pada from public.transaksi where id = :trx), null,
             'transaksi ditandai batal, bukan dihapus' );
select is( (select count(*) from public.transaksi where id = :trx)::int, 1,
           'baris transaksi tetap ada' );
select is( (select stok from public.v_stok_bahan where id = 950), 1000::numeric,
           'stok kembali seperti sebelum transaksi' );
select is( (select saldo from public.v_saldo_kas where id = 606), 0::numeric,
           'kas kembali seperti sebelum transaksi' );

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `batalkan_transaksi() ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new rpc_batalkan_transaksi
```

```sql
-- Pembatalan BUKAN delete. Transaksi ditandai batal dan ledger diberi baris
-- pembalik, sehingga riwayat dan alasannya tetap utuh.
create function public.batalkan_transaksi(p_transaksi_id bigint, p_alasan text)
returns void
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid uuid := (select auth.uid());
  v_trx public.transaksi%rowtype;
  v_g   record;
begin
  if privat.peran_saya() <> 'owner' then
    raise exception 'Hanya owner yang boleh membatalkan transaksi' using errcode = '42501';
  end if;
  if coalesce(btrim(p_alasan), '') = '' then
    raise exception 'Alasan pembatalan wajib diisi' using errcode = 'P0011';
  end if;

  select * into v_trx from public.transaksi where id = p_transaksi_id for update;
  if not found then
    raise exception 'Transaksi % tidak ditemukan', p_transaksi_id using errcode = 'P0012';
  end if;
  if v_trx.dibatalkan_pada is not null then
    raise exception 'Transaksi % sudah dibatalkan', p_transaksi_id using errcode = 'P0013';
  end if;

  -- Balikkan setiap gerakan stok milik transaksi ini.
  for v_g in
    select sg.bahan_id, sg.jumlah
    from public.stok_gerakan sg
    join public.transaksi_item ti on ti.id = sg.ref_id
    where sg.ref_tabel = 'transaksi_item' and ti.transaksi_id = p_transaksi_id
  loop
    insert into public.stok_gerakan (bahan_id, jenis, jumlah, ref_tabel, ref_id,
                                     catatan, dicatat_oleh)
    values (v_g.bahan_id, 'koreksi', -v_g.jumlah, 'transaksi', p_transaksi_id,
            format('Pembatalan: %s', p_alasan), v_uid);
  end loop;

  -- Balikkan uangnya.
  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, ref_tabel, ref_id,
                                  catatan, dicatat_oleh, shift_id)
  select k.wadah_id, 'penjualan', -k.jumlah, 'transaksi', p_transaksi_id,
         format('Pembatalan: %s', p_alasan), v_uid, privat.shift_terbuka()
  from public.kas_gerakan k
  where k.ref_tabel = 'transaksi' and k.ref_id = p_transaksi_id
    and k.kategori_kode = 'penjualan';

  update public.transaksi
  set dibatalkan_pada = now(), dibatalkan_oleh = v_uid, alasan_batal = p_alasan
  where id = p_transaksi_id;
end;
$$;

revoke execute on function public.batalkan_transaksi(bigint, text) from public;
grant  execute on function public.batalkan_transaksi(bigint, text) to authenticated;
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 5 test di `12_batalkan_transaksi.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): RPC pembatalan transaksi lewat baris pembalik"
```

---

### Task 14: Kunci hak akses

**Files:**
- Create: `supabase/migrations/<ts>_kunci_hak_akses.sql`
- Create: `supabase/tests/13_hak_akses.sql`

**Interfaces:**
- Consumes: seluruh tabel dan function Task 1–13
- Produces: pencabutan seluruh privilege `anon` pada tabel baru

- [ ] **Step 1: Tulis test yang gagal**

Isi `supabase/tests/13_hak_akses.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(6);

-- anon tidak boleh punya privilege apa pun di tabel baru
select is(
  (select count(*)::int from information_schema.role_table_grants
   where grantee = 'anon' and table_schema = 'public'
     and table_name in ('bahan','bahan_harga','produk','resep_versi','resep_baris',
                        'stok_gerakan','kas_wadah','kas_kategori','kas_gerakan',
                        'tutup_kasir','transaksi','transaksi_item','pengguna','shift')),
  0,
  'anon tidak punya privilege di tabel baru'
);

-- kasir tidak boleh melihat kas milik owner
select tes_buat_pengguna('99999999-9999-9999-9999-999999999999', 'owner', 'owner');
select tes_buat_pengguna('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'kasir', 'kasir');
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (607, 'Laci', 'tunai');
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, dicatat_oleh)
  values (607, 'modal_masuk', 5000000, '99999999-9999-9999-9999-999999999999');

select tes_jadi('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
select is( (select count(*)::int from public.kas_gerakan), 0,
           'kasir tidak melihat kas_gerakan milik owner' );

-- kasir tidak boleh mengubah master data
select throws_ok(
  $$ insert into public.produk (nama, kategori) values ('Curang', 'x') $$,
  '42501', null, 'kasir tidak boleh menambah produk'
);
select throws_ok(
  $$ insert into public.bahan (nama, jenis, satuan) values ('Curang', 'non_bean', 'pcs') $$,
  '42501', null, 'kasir tidak boleh menambah bahan'
);
reset role;

select tes_jadi('99999999-9999-9999-9999-999999999999');
select is( (select count(*)::int from public.kas_gerakan), 1,
           'owner melihat seluruh kas_gerakan' );
reset role;

-- view wajib security_invoker
select is(
  (select count(*)::int from pg_class c
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'v'
     and not coalesce((select option_value::boolean
                       from pg_options_to_table(c.reloptions)
                       where option_name = 'security_invoker'), false)),
  0,
  'semua view memakai security_invoker'
);

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `anon tidak punya privilege di tabel baru` gagal (Supabase memberi grant default ke `anon`).

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new kunci_hak_akses
```

```sql
-- Anon key bersifat publik. Di sistem lama role anon memegang seluruh privilege
-- tabel (arwdDxtm) dan yang menahannya hanya RLS — tanpa lapisan kedua.
-- Di sini grant itu dicabut, sehingga RLS bukan satu-satunya penjaga.
--
-- PENTING: pencabutan ini HANYA menyentuh tabel baru. Tabel lama
-- (transactions, ingredients, dst.) sengaja tidak disentuh karena aplikasi lama
-- masih dipakai berjualan sampai cutover.
revoke all on table
  public.pengguna, public.shift,
  public.bahan, public.bahan_harga,
  public.produk, public.resep_versi, public.resep_baris,
  public.stok_gerakan,
  public.kas_wadah, public.kas_kategori, public.kas_gerakan, public.tutup_kasir,
  public.transaksi, public.transaksi_item
from anon;

revoke all on public.v_stok_bahan   from anon;
revoke all on public.v_saldo_kas    from anon;
revoke all on public.v_harga_produk from anon;

revoke all on sequence public.transaksi_nomor_seq from anon;

-- Grant eksplisit untuk authenticated; RLS yang menyaring barisnya.
grant select                 on public.pengguna, public.shift, public.bahan,
                                public.bahan_harga, public.produk, public.resep_versi,
                                public.resep_baris, public.kas_wadah, public.kas_kategori,
                                public.kas_gerakan, public.tutup_kasir,
                                public.transaksi, public.transaksi_item
                             to authenticated;
grant insert, update         on public.pengguna, public.shift to authenticated;
grant insert, update, delete on public.bahan, public.bahan_harga, public.produk,
                                public.resep_versi, public.resep_baris,
                                public.kas_wadah to authenticated;
grant insert                 on public.kas_gerakan, public.tutup_kasir to authenticated;
grant update                 on public.transaksi to authenticated;
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 6 test di `13_hak_akses.sql`.

- [ ] **Step 5: Jalankan advisor keamanan Supabase**

```bash
npx supabase@2.117.0 db lint --level warning --local
```

Perbaiki temuan yang berkaitan dengan tabel baru. Abaikan temuan pada tabel lama.

- [ ] **Step 6: Commit**

```bash
git add supabase/
git commit -m "feat(db): cabut grant anon di tabel baru + grant eksplisit authenticated"
```

---

### Task 15: Kunci "tanpa trigger" pada tabel transaksi

**Files:**
- Create: `supabase/tests/14_tanpa_trigger.sql`

**Interfaces:**
- Consumes: seluruh schema
- Produces: —

Test ini tidak punya migration. Tugasnya menjaga agar bug potong-dobel tidak bisa lahir kembali: siapa pun yang menambahkan trigger di tabel transaksi akan membuat suite gagal.

- [ ] **Step 1: Tulis test**

Isi `supabase/tests/14_tanpa_trigger.sql`:

```sql
begin;
select plan(2);

-- Bug produksi 2026-09: trigger trg_stock_decrement_on_sale pada transaction_items
-- berjalan bersamaan dengan pengurangan stok di dalam RPC, sehingga setiap
-- penjualan memotong stok dua kali. Di schema baru, penulisan stok hanya boleh
-- terjadi di dalam RPC — tidak ada trigger sama sekali di tabel transaksi.
select is(
  (select count(*)::int from pg_trigger t
   join pg_class c on c.oid = t.tgrelid
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relname in ('transaksi', 'transaksi_item')
     and not t.tgisinternal),
  0,
  'tidak ada trigger pada transaksi maupun transaksi_item'
);

-- Ledger hanya boleh punya trigger penolak UPDATE/DELETE, tidak lebih.
select is(
  (select count(*)::int from pg_trigger t
   join pg_class c on c.oid = t.tgrelid
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relname in ('stok_gerakan', 'kas_gerakan')
     and not t.tgisinternal
     and t.tgname not in ('stok_gerakan_append_only', 'kas_gerakan_append_only')),
  0,
  'ledger tidak punya trigger selain penolak UPDATE/DELETE'
);

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan seluruh suite**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS pada semua file test.

- [ ] **Step 3: Commit**

```bash
git add supabase/
git commit -m "test(db): kunci larangan trigger di tabel transaksi & ledger"
```

---

### Task 16: Dokumentasi dan penutup tahap

**Files:**
- Create: `supabase/README.md`
- Modify: `README.md`

**Interfaces:**
- Consumes: —
- Produces: —

- [ ] **Step 1: Tulis `supabase/README.md`**

```markdown
# Database POS Toko Terang (schema baru)

Schema baru untuk perombakan POS. Menumpang project Supabase yang sama dengan
aplikasi lama; nama tabel tidak ada yang bertabrakan.

## Menjalankan lokal

```bash
sudo systemctl start docker
npx supabase@2.117.0 start
npx supabase@2.117.0 db reset      # terapkan seluruh migration
npx supabase@2.117.0 test db       # jalankan pgTAP
```

Mematikan stack: `npx supabase@2.117.0 stop --no-backup`

## Aturan yang tidak boleh dilanggar

1. **Tidak ada trigger** pada `transaksi`, `transaksi_item`, `stok_gerakan`,
   `kas_gerakan` selain penolak UPDATE/DELETE. Dijaga oleh `tests/14_tanpa_trigger.sql`.
   Aturan ini lahir dari bug produksi yang memotong stok dua kali.
2. **Ledger append-only.** Koreksi lewat baris baru, bukan UPDATE.
3. **Harga dan HPP hanya dihitung di SQL**, tidak diduplikasi ke TypeScript.
4. **Setiap view** memakai `with (security_invoker = true)`.
5. **Setiap function baru:** `revoke execute ... from public` lalu grant eksplisit.

## Membuat migration baru

```bash
npx supabase@2.117.0 migration new <nama_dalam_bahasa_indonesia>
```

Jangan mengarang nama file migration.
```

- [ ] **Step 2: Tambahkan bagian di README utama**

Sisipkan setelah bagian "Dokumentasi" di `README.md`:

```markdown
## Perombakan ke SvelteKit (sedang berjalan)

- Spec desain: `docs/specs/2026-09-08-rombak-pos-sveltekit-design.md`
- Audit schema produksi: `docs/audit-schema-produksi.md`
- Plan per tahap: `docs/plans/2026-09-08-tahap-*.md`
- Database schema baru: `supabase/` — lihat `supabase/README.md`

Aplikasi vanilla JS di root masih dipakai berjualan sampai cutover.
```

- [ ] **Step 3: Jalankan seluruh suite sekali lagi**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS pada seluruh 14 file test.

- [ ] **Step 4: Commit**

```bash
git add supabase/README.md README.md
git commit -m "docs(db): panduan schema baru + aturan yang tidak boleh dilanggar"
```

---

## Definisi selesai tahap 0b

- [ ] `npx supabase@2.117.0 test db` hijau seluruhnya di stack lokal
- [ ] 14 tabel, 3 view, dan 16 function terpasang — `peran_saya`, `shift_terbuka`,
      `tolak_ubah_ledger`, `harga_bahan`, `resep_aktif`, `hitung_hpp`, `hitung_harga_jual`,
      `nomor_transaksi`, `buat_transaksi`, `catat_pembelian_bean`, `catat_opname`,
      `catat_keluar_stok`, `catat_kas`, `transfer_kas`, `tutup_kasir_harian`,
      `batalkan_transaksi`
- [ ] `npx supabase@2.117.0 db lint --level warning --local` bersih untuk tabel baru
- [ ] Tidak ada satu pun migration yang dijalankan ke project remote
- [ ] Tidak ada file aplikasi lama yang berubah
