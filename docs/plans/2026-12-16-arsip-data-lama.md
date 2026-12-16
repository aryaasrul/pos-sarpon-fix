# Arsip Data Aplikasi Lama Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Mengunci 8 tabel dan 5 function aplikasi lama di produksi menjadi read-only lewat satu migration yang aman dijalankan di lokal, beserta skrip cek hak dan runbook hari peralihan.

**Architecture:** Satu file migration berisi blok `do $$ … $$` yang mencabut hak hanya pada objek yang ada (`to_regclass` / `to_regprocedure`), sehingga no-op di stack lokal. Pembuktian memakai skrip cek hak (hanya baca) yang dijalankan di produksi: RED sebelum penguncian, GREEN di dalam transaksi uji yang di-rollback, lalu RED lagi setelah rollback.

**Tech Stack:** PostgreSQL 17 (Supabase), SQL murni. Akses produksi lewat konektor Supabase `execute_sql`, project `rnohilsczuqdcsquhpmp`.

**Spec:** `docs/specs/2026-12-16-arsip-data-lama-design.md`

## Global Constraints

- Tidak ada dependency baru.
- Agen **tidak** menerapkan migration ke produksi. Satu-satunya SQL yang mengubah hak di produksi adalah uji kering di dalam `begin; … rollback;` (Task 2 Step 3), dan Step 4 membuktikan rollback-nya.
- Tidak ada baris data yang dihapus atau diubah. `update_updated_at_column()` tidak disentuh.
- Tabel lama: `transactions`, `transaction_items`, `expenses`, `ingredients`, `menu_items`, `recipe_ingredients`, `books`, `app_settings`.
- Function lama: `create_transaction(numeric, numeric, text, jsonb, text)`, `decrement_ingredient_stock(integer, numeric)`, `decrement_book_stock(integer, integer)`, `trg_decrement_stock_on_sale()`, `generate_transaction_code()`.
- `anon` → semua hak dicabut. `authenticated` → semua dicabut **kecuali SELECT**. `service_role` tidak disentuh.
- Komentar tabel persis: `ARSIP aplikasi lama — read-only sejak <YYYY-MM-DD>` (tanggal = `current_date` saat migration jalan).
- Nama file migration: `supabase/migrations/<YYYYMMDDHHMMSS>_arsipkan_tabel_lama.sql`, versi harus lebih besar dari `20261024052609`.
- Komentar SQL berbahasa Indonesia, gaya `20260912154519_kunci_hak_akses.sql`.
- Kerjakan di branch `feat/arsip-data-lama` yang dibuat dari `feat/tema-brutal`.

## Review Focus

1. **Function lain yang bisa menulis ke tabel lama** di luar daftar lima — reviewer mencocokkan hasil pindai katalog Task 1 Step 3 dengan daftar di migration.
2. **Tabel baru ikut terkunci tanpa sengaja** — skrip cek memuat baris kontrol untuk `transaksi`/`produk` yang harus tetap bisa dibaca `authenticated`.
3. **`authenticated` kehilangan SELECT** — arsip harus tetap terbaca; skrip cek memuat baris SELECT dengan `seharusnya = true`.
4. **Migration gagal di stack lokal** karena tabel lama tidak ada — reviewer membaca bahwa setiap pernyataan dijaga `to_regclass`/`to_regprocedure` dan tidak ada referensi langsung di luar blok terjaga (Docker belum terpasang, jadi `db reset` tidak bisa dijalankan).
5. **Migration dijalankan dua kali** (mis. setelah `migration repair` keliru) — REVOKE dan COMMENT idempoten; reviewer memastikan tidak ada `create`/`insert` yang akan bentrok.

---

### Task 1: Skrip cek hak arsip + baseline RED

**Files:**
- Create: `supabase/snippets/cek-arsip-tabel-lama.sql`

**Interfaces:**
- Produces: query yang mengembalikan kolom `objek text, peran text, hak text, ada boolean, seharusnya boolean`, diakhiri query ringkasan yang mengembalikan satu baris `salah bigint` = jumlah baris dengan `ada <> seharusnya`. Task 2 dan runbook memakai angka `salah` ini.

- [ ] **Step 1: Tulis skrip cek**

Isi skrip (CTE lalu dua select — rincian lalu ringkasan):
- Untuk tiap tabel lama yang `to_regclass` tidak null × peran `anon`, `authenticated` × hak `SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER`: `ada = has_table_privilege(peran, tabel, hak)`, `seharusnya = (peran = 'authenticated' and hak = 'SELECT')`.
- Untuk tiap sequence `pg_get_serial_sequence('public.'||tabel, 'id')` yang tidak null × kedua peran × hak `USAGE, SELECT, UPDATE`: `ada = has_sequence_privilege(...)`, `seharusnya = false`.
- Untuk tiap function lama yang `to_regprocedure` tidak null × kedua peran × `EXECUTE`: `ada = has_function_privilege(...)`, `seharusnya = false`.
- Baris kontrol: `authenticated` SELECT di `public.transaksi` dan `public.produk`, `seharusnya = true`.
- Hanya `select`; tidak ada pernyataan yang mengubah apa pun.

- [ ] **Step 2: Jalankan di produksi (baseline RED)**

Run: isi skrip lewat `execute_sql` project `rnohilsczuqdcsquhpmp`.
Expected: ringkasan `salah` ≥ 114 (56 hak `anon` di tabel + 48 hak non-SELECT `authenticated` + 10 EXECUTE, ditambah hak sequence). Dua baris kontrol dan 8 baris SELECT `authenticated` bernilai `ada = true`.

- [ ] **Step 3: Pindai function lain yang menyentuh tabel lama**

Run (hanya baca):
```sql
select p.proname, pg_get_function_identity_arguments(p.oid), p.prosecdef
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.prosrc ~* '\m(transactions|transaction_items|expenses|ingredients|menu_items|recipe_ingredients|books|app_settings)\M';
```
Expected: hanya function dari daftar Global Constraints (boleh kurang). Function lain yang muncul → masukkan ke migration Task 2 dan skrip cek, lalu catat sebagai Ruling.

- [ ] **Step 4: Commit**

```bash
git add supabase/snippets/cek-arsip-tabel-lama.sql
git commit -m "chore(db): skrip cek hak arsip tabel lama"
```

### Task 2: Migration arsip + uji kering di produksi

**Files:**
- Create: `supabase/migrations/<YYYYMMDDHHMMSS>_arsipkan_tabel_lama.sql`

**Interfaces:**
- Consumes: `supabase/snippets/cek-arsip-tabel-lama.sql` (ringkasan `salah`) dari Task 1.
- Produces: file migration yang dijalankan pemilik di hari peralihan (Task 3 merujuk nama versinya).

- [ ] **Step 1: Tulis migration**

Satu blok `do $$ declare t text; s text; f text; begin … end $$;`:
- Loop tabel lama: lewati bila `to_regclass('public.'||t)` null; `revoke all on table … from anon`; `revoke insert, update, delete, truncate, references, trigger on table … from authenticated`; `s := pg_get_serial_sequence('public.'||t, 'id')` → bila tidak null `revoke all on sequence … from anon, authenticated`; `comment on table … is 'ARSIP aplikasi lama — read-only sejak ' || current_date`. Pakai `execute format(...)` dengan `%I`/`%s`/`%L`.
- Loop signature function lama: lewati bila `to_regprocedure(f)` null; `revoke execute on function … from public, anon, authenticated`.
- Komentar kepala file menjelaskan: kenapa dijaga (tabel lama tidak ada di lokal), kenapa SELECT `authenticated` disisakan, kenapa function DEFINER harus dicabut, dan bahwa sejak migration ini aplikasi lama tidak bisa berjualan.

- [ ] **Step 2: Cek statis untuk lokal**

Run: `grep -nE "public\.(transactions|transaction_items|expenses|ingredients|menu_items|recipe_ingredients|books|app_settings)\b" supabase/migrations/*_arsipkan_tabel_lama.sql`
Expected: tidak ada baris di luar komentar (semua nama tabel hanya muncul sebagai literal di array/loop). `db reset` lokal tidak bisa dijalankan tanpa Docker — catat di ledger.

- [ ] **Step 3: Uji kering di produksi (GREEN di dalam transaksi)**

Run satu panggilan `execute_sql`: `begin;` + isi migration + query ringkasan skrip cek + `rollback;`.
Expected: ringkasan `salah = 0`.

- [ ] **Step 4: Buktikan rollback**

Run: skrip cek Task 1 sekali lagi (panggilan terpisah).
Expected: `salah` sama dengan angka baseline Task 1 Step 2. Jika berbeda, **berhenti** dan laporkan ke pemilik — hak produksi berubah.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/*_arsipkan_tabel_lama.sql
git commit -m "feat(db): migration arsip tabel dan function aplikasi lama"
```

### Task 3: Runbook hari peralihan

**Files:**
- Create: `docs/runbook-peralihan.md`

**Interfaces:**
- Consumes: nama versi migration Task 2, skrip cek Task 1, urutan §5 spec.

- [ ] **Step 1: Tulis runbook**

Daftar centang delapan langkah §5 spec, dengan perintah persis di langkah 5–6:
- isi file migration dijalankan di SQL Editor project `sarpon-pos`,
- `npx supabase@2.117.0 migration repair --status applied <versi> --project-ref rnohilsczuqdcsquhpmp`,
- skrip cek → `salah` harus 0,
- `select count(*) from transactions` sebagai pengguna login → 564 (atau jumlah terakhir sebelum berhenti).
Tambahkan bagian "Kalau perlu membatalkan penguncian" berisi GRANT balik yang setara dengan hak §2 spec (hanya dipakai bila hari peralihan batal), dan peringatan bahwa server `pos-produksi` lokal (port 5174) menulis ke produksi.

- [ ] **Step 2: Cek silang**

Run: `grep -c "^- \[ \]" docs/runbook-peralihan.md`
Expected: ≥ 8. Bandingkan urutan dengan §5 spec baris demi baris.

- [ ] **Step 3: Commit**

```bash
git add docs/runbook-peralihan.md
git commit -m "docs: runbook hari peralihan ke aplikasi baru"
```
