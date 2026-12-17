# Varian bean, daftar bean per menu, dan ubah lot — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Setiap menu kopi hanya menawarkan varian bean yang terdaftar untuknya, dengan takaran per varian, dan lot bean bisa diubah setelah disimpan.

**Architecture:** Dua tabel master baru (`bean_varian`, `menu_bean`) dan kolom `bahan.varian_id`. Takaran bean pindah dari slot resep ke `menu_bean`, dan dipakai di `hitung_hpp`, `v_harga_produk`, serta `buat_transaksi`. Lima RPC owner-only mengelolanya. UI mengikuti di Katalog → Bahan dan halaman resep menu.

**Tech Stack:** Postgres 17 (Supabase), pgTAP, SvelteKit 2 + Svelte 5, Tailwind 4, Vitest.

**Spec:** `docs/specs/2026-12-17-varian-bean-design.md`

## Global Constraints

- Repo `C:\Users\aryaz\Documents\website-toko-V2`. Branch baru `feat/varian-bean` dari `feat/tema-brutal`. Merge balik dan push **hanya atas izin Arya untuk fitur ini**; tidak pernah ke `main`.
- Tidak ada dependency baru. Nama, pesan, dan komentar dalam bahasa Indonesia.
- Setiap RPC: `security definer`, `set search_path = public, privat, pg_temp`, owner saja lewat `privat.peran_saya() is distinct from 'owner'` → `42501`. Revoke execute dari `public` **dan** `anon`, grant ke `authenticated`.
- Errcode baru: `P0026` kombinasi menu × varian tidak terdaftar, `P0027` varian tidak ada/nonaktif, `P0028` produk tidak punya slot bean, `P0029` baris daftar bean tidak valid/ganda, `P0030` jenis varian tidak dikenal, `P0031` lot bean tidak ditemukan. Gram/harga ≤ 0 tetap `P0004`/`P0021`.
- Definisi terbaru `buat_transaksi`, `v_harga_produk`, `hitung_hpp` diambil dari production (`pg_get_functiondef` / `pg_get_viewdef`), **bukan** dari migration lama, karena `20261024052609_buku_stok_penjualan.sql` sudah mengubahnya.
- Production adalah satu-satunya database. Bukti migration adalah dry-run dalam transaksi yang dibatalkan, lalu bukti production tidak berubah, baru diterapkan. **Menerapkan migration fitur ini ke production butuh izin Arya** (izin untuk fitur stok awal tidak berlaku di sini) — tanyakan saat Arya menyetujui plan ini.
- Laporan untung per lot tidak diubah (spec §6 menyerahkannya ke pembangun): kolom `kelompok` tetap dibaca laporan, hanya tidak diisi lagi oleh lot baru.
- Di blok `exception` dry-run selalu pakai `when others or assert_failure` (P0004 = SQLSTATE `assert_failure`).
- Commit: `git -c user.name=aryaasrul -c user.email=arya.asrul453@gmail.com commit`, pesan diakhiri `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Merge juga memakai flag identitas yang sama.

## Review Focus

1. Lot dari varian yang tidak terdaftar di menu tidak muncul di `v_harga_produk` **dan** ditolak `buat_transaksi` (P0026), walau lotnya aktif dan berstok.
2. Potongan stok bean = gram `menu_bean` × qty, bukan `resep_baris.jumlah`; dua menu dengan takaran berbeda memotong lot yang sama dengan jumlah berbeda.
3. Ubah harga lot di hari yang sama dengan harga terakhir (`bahan_harga` unik per lot+tanggal) memperbarui baris hari itu, tidak gagal 23505; harga tanggal lalu tidak berubah.
4. Varian nonaktif ditolak untuk lot baru dan baris menu baru (P0027), tetapi lot lama dari varian itu tetap terjual.
5. `atur_menu_bean` dengan daftar kosong mengosongkan daftar menu itu (menu hilang dari Kasir), bukan error.

---

### Task 1: Skema varian dan daftar bean

**Files:**
- Create: `supabase/migrations/20261217100000_varian_bean_skema.sql`
- Create: `supabase/tests/25_varian_bean_skema.sql`

**Interfaces — Produces:**
- `public.bean_varian(id bigint identity pk, nama text not null, jenis text not null check in ('espresso','filter','lainnya'), aktif boolean not null default true, dibuat_pada timestamptz default now())` + unique index `lower(btrim(nama))`.
- `public.bahan.varian_id bigint references bean_varian(id)`; check `(jenis = 'bean') = (varian_id is not null)` sebagai `not valid` lalu `validate` setelah data diisi.
- `public.menu_bean(produk_id bigint references produk(id) on delete cascade, varian_id bigint references bean_varian(id) on delete restrict, gram numeric(12,3) not null check (gram > 0), primary key (produk_id, varian_id))`.
- RLS: baca `authenticated`, tulis owner (pola `kas_wadah_baca` / `kas_wadah_kelola`); revoke dari anon.

- [ ] **Step 1: pgTAP** — tabel dan kolom ada; anon tidak bisa select `bean_varian`/`menu_bean`; nama varian "Bajawa" dan "bajawa " ganda → `23505`; jenis `'seasonal'` → `23514`; gram 0 → `23514`; insert bahan bean tanpa varian → `23514`; insert bahan non_bean dengan varian → `23514`; kasir tidak bisa insert `menu_bean` (RLS: 0 baris / `42501`).
- [ ] **Step 2: Migration** — tabel, kolom, RLS, lalu data: `insert into bean_varian (nama, jenis) values ('Bajawa','espresso')`, pasang ke setiap `bahan` bean bernama Bajawa, lalu varian per nama lot untuk lot bean lain yang mungkin ada (jenis `'lainnya'`), baru `validate constraint`.
- [ ] **Step 3: Commit** `feat(db): skema varian bean dan daftar bean per menu`.

### Task 2: Harga, kasir, dan transaksi memakai takaran per varian

**Files:**
- Create: `supabase/migrations/20261217100100_varian_bean_harga.sql`
- Create: `supabase/tests/26_varian_bean_harga.sql`
- Modify (fixture saja): `supabase/tests/07_harga_produk.sql`, `08_buat_transaksi.sql`, `12_batalkan_transaksi.sql`, `17_laporan.sql` — tiap lot bean diberi `varian_id` dan produk berslot bean diberi baris `menu_bean` dengan gram = `jumlah` slot lama, sehingga ekspektasi angka lama tetap berlaku.

**Interfaces — Consumes:** Task 1. **Produces:** `privat.takaran_bean(p_produk_id bigint, p_lot_id bigint) returns numeric` (gram dari `menu_bean` lewat `bahan.varian_id`, NULL bila tidak terdaftar); `hitung_hpp`, `v_harga_produk`, `buat_transaksi` dengan tanda tangan tidak berubah.

- [ ] **Step 1: Ambil definisi terbaru** dari production untuk ketiga objek dan simpan sebagai dasar migration (`create or replace`).
- [ ] **Step 2: pgTAP 26** — fixture: produk A slot bean, produk B slot bean; varian V1 (A 18 g, B 25 g), varian V2 (tidak terdaftar di mana pun); lot L1 (V1, Rp 300/g, stok 1000), L2 (V2, stok 1000).
  - `v_harga_produk` berisi (A,L1) dan (B,L1), tidak berisi L2.
  - `hitung_hpp(A,L1)` = biaya_lain + 18×300; `hitung_hpp(B,L1)` = biaya_lain + 25×300; `hitung_hpp(A,L2)` is null.
  - `buat_transaksi` A×L2 → `P0026`; A×L1 qty 2 menulis `stok_gerakan` −36 di L1; B×L1 qty 1 menulis −25.
  - Lot L1 dinonaktifkan → hilang dari view (perilaku lama tetap).
- [ ] **Step 3: Migration** — `takaran_bean`, lalu bagian bean `hitung_hpp` = `takaran_bean × harga_bahan`; `v_harga_produk` join lot ke `menu_bean` lewat varian; `buat_transaksi`: setelah validasi lot, `takaran_bean` null → raise P0026 `'% tidak bisa dibuat dengan bean %'`; loop potong stok memakai `takaran_bean` untuk baris `peran = 'bean'`. Grant/revoke objek yang diganti dipertahankan seperti semula.
- [ ] **Step 4: Perbarui fixture** tes 07/08/12/17 seperti di Files.
- [ ] **Step 5: Commit** `feat(db): takaran bean per menu di harga dan transaksi`.

### Task 3: RPC varian, daftar bean menu, ubah lot, dan form lot

**Files:**
- Create: `supabase/migrations/20261217100200_varian_bean_rpc.sql`
- Create: `supabase/tests/27_varian_bean_rpc.sql`
- Modify: `supabase/tests/09_pembelian_bean.sql`, `22_stok_awal_bean.sql` (panggilan memakai `p_varian_id`)

**Interfaces — Produces:**
- `simpan_varian_bean(p_id bigint, p_nama text, p_jenis text, p_aktif boolean) returns bigint` — `p_id` null = baru; 23505 dibiarkan naik (service menerjemahkan).
- `atur_menu_bean(p_produk_id bigint, p_baris jsonb) returns integer` — `[{varian_id, gram}]`; hapus semua baris menu itu lalu insert; produk tanpa slot bean di resep aktif → P0028; varian ganda / gram ≤ 0 / bentuk salah → P0029; varian nonaktif yang **belum** ada di daftar → P0027 (yang sudah ada boleh tetap).
- `ubah_lot_bean(p_lot_id bigint, p_nama text, p_varian_id bigint, p_roaster text, p_proses text, p_tgl_roast date, p_harga_per_gram numeric, p_aktif boolean) returns void` — lot bukan bean → P0031; varian nonaktif dan berbeda dari varian lot sekarang → P0027; harga berbeda dari `harga_bahan(lot)` → upsert `bahan_harga (lot, current_date)` `on conflict (bahan_id, berlaku_dari) do update`.
- `catat_pembelian_bean(p_nama, p_roaster, p_proses, p_tgl_roast, p_gram, p_harga_total, p_wadah_id, p_varian_id bigint)` dan `catat_stok_awal_bean(p_nama, p_roaster, p_proses, p_tgl_roast, p_varian_id bigint, p_gram, p_harga_per_gram)` — **drop** tanda tangan lama (dengan `p_kelompok`), buat baru; varian tidak ada/nonaktif → P0027; `kelompok` tidak diisi lagi.

- [ ] **Step 1: pgTAP 27** — untuk setiap RPC: anon tanpa EXECUTE, kasir → 42501; skenario Interfaces di atas termasuk Review Focus 3, 4, 5; nama varian ganda → 23505.
- [ ] **Step 2: Migration** sesuai Interfaces.
- [ ] **Step 3: Perbarui tes 09 dan 22.**
- [ ] **Step 4: Commit** `feat(db): RPC varian bean, daftar bean menu, dan ubah lot`.

### Task 4: Dry-run, terapkan, dan tipe

**Files:** Modify `src/lib/types/db.ts`, `src/lib/server/supabase.ts`.

- [ ] **Step 1: RED** — `to_regclass('public.bean_varian')` null di production.
- [ ] **Step 2: Dry-run** — satu kiriman: ketiga migration + skenario pgTAP 25–27 sebagai pengecekan SQL biasa dengan owner `b90fb2e7-9ccb-4667-b58c-91c4d526917d` dan kasir sementara; `raise exception 'HASIL_DRY_RUN gagal=% %'`. Expected `gagal=0`, lalu Step 1 diulang tetap null.
- [ ] **Step 3: Terapkan** (hanya bila Arya sudah mengizinkan) ketiga migration (urut), `list_migrations`, ganti nama file ke versi production. Expected: Bajawa punya varian; `v_harga_produk` tanpa baris bean (daftar kosong); anon tanpa EXECUTE di kelima RPC.
- [ ] **Step 4: Tipe** — tabel `bean_varian`, `menu_bean`, kolom `bahan.varian_id`, dan kelima fungsi ditambah tangan ke `db.ts` (hapus tanda tangan lama `catat_pembelian_bean`/`catat_stok_awal_bean`); `NullableArgs` untuk `p_roaster|p_proses|p_tgl_roast` di keduanya dan `ubah_lot_bean`, `p_id` di `simpan_varian_bean`. `npm run cek` → 0 errors setelah Task 5 (boleh merah di antara keduanya; commit bersama Task 5 bila perlu).
- [ ] **Step 5: Commit** `chore(db): terapkan varian bean ke production dan tipe`.

### Task 5: Domain dan service

**Files:**
- Create: `src/lib/domain/varian-bean.ts`, `src/lib/domain/varian-bean.test.ts`
- Create: `src/lib/services/varian-bean.ts`, `src/lib/services/varian-bean.test.ts`
- Modify: `src/lib/services/bahan.ts` (Bahan + `varian_id`, `varian_nama`, `varian_jenis`; `catatPembelianBean` pakai `varianId`), `src/lib/services/stok-awal.ts`, `src/lib/domain/stok-awal.ts` (+tes) — `kelompok` diganti `varianId`.

**Interfaces — Produces:**
- `type JenisVarian = 'espresso' | 'filter' | 'lainnya'`; `type Varian = { id; nama; jenis: JenisVarian; aktif: boolean }`.
- `bacaFormVarian(d): Hasil<{ id: number | null; nama: string; jenis: JenisVarian; aktif: boolean }>`.
- `bacaFormMenuBean(d): Hasil<{ varian_id: number; gram: number }[]>` — field `gram_<varian_id>`; kosong dilewati; boleh menghasilkan daftar kosong; gram ≤ 0 atau bukan angka → pesan.
- `bacaFormUbahLot(d): Hasil<{ id; nama; varianId; roaster; proses; tglRoast; hargaPerGram; aktif }>`.
- `daftarVarian(db, { aktifSaja?: boolean }): Promise<Varian[]>`, `simpanVarian(db, isi): Promise<number>` (23505 → `'Nama varian sudah dipakai'`), `daftarMenuBean(db, produkId): Promise<{ varian_id; nama; jenis; gram }[]>`, `aturMenuBean(db, produkId, baris): Promise<number>`, `ambilLot(db, id): Promise<LotBean | null>`, `ubahLot(db, isi): Promise<void>`.

- [ ] **Step 1: Tes gagal** — parser: varian jenis `'seasonal'` → pesan; `gram_3='18'`,`gram_4=''` → `[{varian_id:3,gram:18}]`; semua kosong → `[]` (bukan error); `gram_3='0'` → pesan; ubah lot tanpa varian → pesan; harga 0 → pesan. Service: pemetaan parameter RPC persis, 23505 varian diterjemahkan.
- [ ] **Step 2:** vitest berkas-berkas itu → FAIL.
- [ ] **Step 3:** implementasi.
- [ ] **Step 4:** `npm test` → semua lulus; `npm run cek` → 0 errors.
- [ ] **Step 5: Commit** `feat: domain & service varian bean`.

### Task 6: UI varian dan lot

**Files:**
- Create: `src/routes/(app)/katalog/bahan/varian/+page.server.ts`, `+page.svelte` (daftar + form tambah/ubah, owner saja)
- Create: `src/routes/(app)/katalog/bahan/lot/[id]/+page.server.ts`, `+page.svelte` (form ubah lot)
- Modify: `src/routes/(app)/katalog/bahan/+page.server.ts`, `+page.svelte` — lot menampilkan varian & jenis + tautan **Ubah**; form pembelian dan stok awal memakai `<select name="varian_id">` dari varian aktif (dikelompokkan per jenis) dan tautan "Kelola varian"; field kelompok dihapus.

- [ ] **Step 1:** halaman varian: load owner saja (`error(403)`), action default `bacaFormVarian` → `simpanVarian` → `{ berhasil, pesan: 'Varian tersimpan' }`.
- [ ] **Step 2:** halaman ubah lot: load `ambilLot` (404 bila tidak ada) + varian aktif ditambah varian lot sekarang; action → `ubahLot` → `redirect(303, '/katalog/bahan?lot_diubah=1')`.
- [ ] **Step 3:** perubahan halaman Bahan sesuai Files; bila belum ada varian aktif, form menampilkan "Tambahkan varian dulu" dengan tautan.
- [ ] **Step 4:** `npm run cek`, `npm test`.
- [ ] **Step 5: Commit** `feat(katalog): kelola varian bean dan ubah lot`.

### Task 7: UI daftar bean per menu

**Files:** Modify `src/routes/(app)/katalog/produk/[id]/resep/+page.server.ts`, `+page.svelte`.

- [ ] **Step 1:** load menambah `daftarMenuBean` dan `daftarVarian({ aktifSaja: true })` bila resep aktif punya slot bean; action `bean`: owner saja, `bacaFormMenuBean` → `aturMenuBean` → `{ berhasil, pesan: 'Daftar bean tersimpan' }`.
- [ ] **Step 2:** bagian "Bean yang dipakai": satu baris per varian aktif (dikelompokkan Espresso / Filter / Lainnya) dengan input `gram_<id>` terisi bila terdaftar; varian nonaktif yang masih terdaftar tampil dengan tandanya; kosongkan gram = hapus dari daftar; satu tombol "Simpan daftar bean"; teks bantu: menu hanya muncul di Kasir dengan bean yang terdaftar. Takaran slot bean di editor resep diberi keterangan "tidak dipakai — takaran diatur di Bean yang dipakai" (bukan dihapus).
- [ ] **Step 3:** `npm run cek`, `npm test`.
- [ ] **Step 4: Commit** `feat(katalog): daftar bean per menu`.

### Task 8: Jahit dan verifikasi

- [ ] **Step 1:** `npm run cek` → 0 errors; `npm test` → semua lulus; `npm run build` → sukses.
- [ ] **Step 2:** cek data production: `v_harga_produk` hanya berisi Chocolate (menu kopi belum punya daftar bean).
- [ ] **Step 3:** review seluruh branch; perbaiki temuan Critical/Important dengan tes RED→GREEN.
- [ ] **Step 4:** minta izin Arya untuk merge ke `feat/tema-brutal` dan push. Setelah preview Ready, buka halaman Varian, Ubah lot, dan resep menu sebagai owner tanpa mengirim form; daftar bean menu diisi Arya sendiri (atau Claude atas konfirmasi per menu).
