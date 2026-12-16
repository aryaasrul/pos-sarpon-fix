# Tema Brutal — Penyelesaian Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Menuntaskan tema minimalism-brutalism: semua halaman setelah login dicek dengan data, dirapikan, dan dikunci dengan test, lalu branch siap di-review.

**Architecture:** Tema bekerja lewat override token Tailwind 4 dan aturan global di `src/app.css`, sehingga utility yang sudah ada di halaman ikut berubah tanpa perlu mengubah markup. Halaman yang punya `<style>` sendiri disesuaikan di dalam blok itu. Logic, route, data, dan database tidak disentuh.

**Tech Stack:** SvelteKit 2, Svelte 5 (runes), Tailwind 4 (`@tailwindcss/vite`), Vitest, svelte-check, Supabase lokal.

**Spec:** `docs/specs/2026-12-16-tema-brutal-design.md`

## Status saat plan ditulis

Commit `fc8d1ff` di branch `feat/tema-brutal` sudah berisi:
- token dan aturan global `app.css`, font, ikon Lucide (`ikon-data.ts`, `Ikon.svelte`);
- `Tombol`, `Kolom`, `Pesan`, navbar tab terangkat, dan semua animasi;
- restyle Masuk, Kasir, Kas, Dasbor, Laporan, Stok.

Halaman yang sudah dilihat di browser dengan data contoh: Masuk, Kasir (termasuk bar total dan sheet pesanan), Katalog Produk, Kas, Dasbor, pada lebar 375 px dan 1280 px.

## Global Constraints

- Tidak menambah dependency npm (spec: "Tidak menambah dependency npm").
- Tidak mengubah logic, data, route, atau database (spec: Tujuan).
- Tidak menambah fitur, data, atau field baru (spec: Non-goal).
- Warna hanya dari token spec, lewat variabel `:root` (`--tinta`, `--kertas`, `--sage`, `--mustard`, `--khaki`, `--kopi`, `--oranye`, `--oranye-teks`, `--nonaktif`, `--placeholder`). Tidak ada hex baru di halaman.
- Border 3px tinta (`var(--garis)`), sudut 0, bayangan keras tanpa blur (`var(--bayangan)`).
- Semua animasi `var(--ease)` = `cubic-bezier(.65,0,.35,1)`, durasi `var(--cepat)` 160ms atau `var(--sedang)` 260ms, dan mati di bawah `prefers-reduced-motion`.
- Animasi masuk pada elemen yang punya hover/`transform` sendiri, atau yang berisi elemen `position: fixed`, memakai fill-mode `backwards`, bukan `both`. Dengan `both`, transform yang tersisa menimpa hover dan merusak posisi fixed. `Pesan` dan maskot di halaman Masuk aman memakai `both`.
- Penamaan class dan variabel dalam bahasa Indonesia, mengikuti kode yang ada.
- Commit hanya di `feat/tema-brutal`. Jangan push atau merge tanpa izin Arya.

## Review Focus

1. **Nama ikon salah ketik** (mis. `nama="kalender"` vs `"kalendar"`): `Ikon.svelte` diam-diam jatuh ke ikon kasir, jadi typo tidak pernah ketahuan. Yang diharapkan: typo membuat test gagal. Diuji di Task 1.
2. **Teks panjang** (nama produk/buku/bahan panjang, nominal Rp 10 digit): kartu, stepper, dan bar total tidak boleh meluber atau mendorong tombol keluar layar di lebar 320 px. Dicek di Task 2–4, langkah lebar 320.
3. **Keadaan kosong** (keranjang kosong, daftar riwayat/stok/lot kosong): kotak putus-putus dengan maskot tampil, bukan halaman kosong. Dicek di Task 2–4.
4. **Galat form** (submit dengan field kosong atau nilai minus): `Pesan` galat tampil di atas form dengan bayangan oranye, dan fokus tidak hilang. Dicek di Task 2–3.
5. **Gerakan dikurangi** (`prefers-reduced-motion: reduce`): tidak ada animasi masuk, transisi halaman, atau geser indikator. Konten tetap terlihat (opacity 1). Dicek di Task 5.

---

### Task 1: Test nama ikon

**Files:**
- Create: `src/lib/ui/ikon-data.test.ts`

**Interfaces:**
- Consumes: `ikon: Record<string, NodeIkon[]>` dari `src/lib/ui/ikon-data.ts`.
- Produces: tidak ada (test saja).

- [ ] **Step 1: Tulis test**

Test membaca semua `*.svelte` di `src/` dengan `node:fs` (tanpa dependency baru) dan mengumpulkan nama ikon dari tiga pola:
- `<Ikon nama="x"`;
- string di dalam `nama={... 'x' ... }`;
- `ikon: 'x'` (daftar menu di layout).

```ts
it('setiap nama ikon yang dipakai ada di ikon-data', () => {
  const dipakai = kumpulkanNamaIkon('src');
  expect(dipakai.size).toBeGreaterThanOrEqual(10);
  expect([...dipakai].filter((n) => !(n in ikon))).toEqual([]);
});
it('setiap ikon punya minimal satu elemen gambar', () => {
  for (const [nama, node] of Object.entries(ikon)) expect(node.length, nama).toBeGreaterThan(0);
});
```

- [ ] **Step 2: Jalankan, pastikan gagal kalau ada typo**

Ubah sementara `ikon: 'kas'` di `src/routes/(app)/+layout.svelte` menjadi `'kass'`.
Run: `npx vitest run src/lib/ui/ikon-data.test.ts`
Expected: FAIL dengan `['kass']`. Lalu kembalikan ke `'kas'`.

- [ ] **Step 3: Jalankan lagi**

Run: `npx vitest run src/lib/ui/ikon-data.test.ts`
Expected: PASS, 2 test.

- [ ] **Step 4: Commit**

```bash
git add src/lib/ui/ikon-data.test.ts
git commit -m "test(ui): pastikan semua nama ikon terdaftar"
```

### Task 2: Kas lanjutan dan Shift

**Files:**
- Modify (hanya jika cek menemukan masalah): `src/routes/(app)/kas/pengeluaran/+page.svelte`, `src/routes/(app)/kas/tutup/+page.svelte`, `src/routes/(app)/shift/+page.svelte`, `src/app.css`

**Interfaces:**
- Consumes: kelas global `app.css` (`.tombol-tautan`, `label > span.mb-1`, `.bg-white.shadow-sm`, `.keadaan-kosong`).

**Cara melihat halaman setelah login (berlaku juga untuk Task 3–5):**
- Jalankan Supabase lokal (`npx supabase start`, butuh Docker) dan masuk dengan akun owner dari seed proyek.
- Kalau Docker belum ada: buat halaman pratinjau sementara di `src/routes/(auth)/masuk-pratinjau/+page.svelte`. Halaman ini me-render `(app)/+layout.svelte` beserta halaman target dengan objek `data` contoh, mengikuti bentuk `+page.server.ts` halaman tersebut. Hapus sebelum commit, jangan pernah di-commit.

- [ ] **Step 1: Cek `/kas/pengeluaran`, `/kas/tutup`, `/shift` di lebar 375 dan 1280**

Expected:
- latar kertas, judul 34px kapital;
- input ber-border 3px hitam dengan label mono 10px kapital;
- kartu putih ber-border 3px dengan bayangan 4px;
- tombol hitam dengan bayangan sage, yang terangkat saat hover.

- [ ] **Step 2: Cek lebar 320 dengan nominal `Rp 12.345.678.900` dan submit form kosong**

Expected: tidak ada scroll horizontal. Kalau server menolak, `Pesan` galat tampil.

- [ ] **Step 3: Perbaiki temuan**

Perbaikan masuk ke blok `<style>` halaman itu kalau masalahnya khusus satu halaman, atau ke `app.css` kalau pola yang sama muncul di dua halaman atau lebih. Pakai variabel token saja.

- [ ] **Step 4: Verifikasi**

Run: `npm run cek`
Expected: `0 ERRORS 0 WARNINGS`

- [ ] **Step 5: Commit**

```bash
git add -A src
git commit -m "style(ui): rapikan kas lanjutan dan shift"
```

### Task 3: Katalog lanjutan

**Files:**
- Modify (hanya jika cek menemukan masalah): `src/routes/(app)/katalog/bahan/+page.svelte`, `katalog/bahan/non-bean/+page.svelte`, `katalog/buku/+page.svelte`, `katalog/buku/beli/+page.svelte`, `katalog/buku/form/+page.svelte`, `katalog/produk/[id]/resep/+page.svelte` (punya `<style>` sendiri: `.baris-resep`), `src/lib/ui/TabKatalog.svelte`, `src/app.css`

- [ ] **Step 1: Cek keenam halaman di lebar 375 dan 1280**

Expected:
- tab katalog dengan tab aktif hitam dan hover mustard;
- `details` ber-border 3px, ikon `+` berputar jadi `×` saat dibuka, dan bayangan mustard saat terbuka;
- stok minus atau habis memakai warna `--oranye-teks`;
- baris resep: input takaran sejajar dengan tombol hapus.

- [ ] **Step 2: Cek lebar 320 dengan judul buku 80 karakter dan daftar bahan kosong**

Expected: teks membungkus ke baris baru, dan keadaan kosong menampilkan maskot.

- [ ] **Step 3: Perbaiki temuan** (aturan sama dengan Task 2 Step 3)

- [ ] **Step 4: Verifikasi**

Run: `npm run cek`
Expected: `0 ERRORS 0 WARNINGS`

- [ ] **Step 5: Commit**

```bash
git add -A src
git commit -m "style(ui): rapikan halaman katalog lanjutan"
```

### Task 4: Laporan per lot, Riwayat, Detail stok

**Files:**
- Modify (hanya jika cek menemukan masalah): `src/routes/(app)/laporan/lot/+page.svelte`, `riwayat/+page.svelte`, `stok/[id]/+page.svelte`, `src/app.css`

- [ ] **Step 1: Cek ketiga halaman di lebar 375 dan 1280**

Expected:
- kartu lot dan riwayat sesuai token;
- angka rugi atau batal berwarna `--oranye-teks`;
- tautan `underline` tetap terbaca di latar kertas;
- warna jenis gerakan stok (`warna[g.jenis]`) hanya memakai kelas stone, red, atau green yang sudah dipetakan ke token.

- [ ] **Step 2: Cek riwayat kosong dan lot kosong**

Expected: keadaan kosong menampilkan maskot.

- [ ] **Step 3: Perbaiki temuan** (aturan sama dengan Task 2 Step 3)

- [ ] **Step 4: Verifikasi**

Run: `npm run cek`
Expected: `0 ERRORS 0 WARNINGS`

- [ ] **Step 5: Commit**

```bash
git add -A src
git commit -m "style(ui): rapikan laporan lot, riwayat, dan detail stok"
```

### Task 5: Bersih-bersih dan verifikasi akhir

**Files:**
- Delete: `static/font/Axiforma-Bold.woff2`, `Axiforma-Medium.woff2`, `Axiforma-Regular.woff2`, `Axiforma-SemiBold.woff2` (sudah tidak dirujuk; `grep -rn Axiforma src` kosong)
- Modify: `docs/specs/2026-12-16-tema-brutal-design.md` (bagian Verifikasi)

- [ ] **Step 1: Pastikan Axiforma tidak dirujuk, lalu hapus**

Run: `grep -rn "Axiforma" src static/manifest* 2>/dev/null; git rm static/font/Axiforma-*.woff2`
Expected: grep kosong, empat file terhapus.

- [ ] **Step 2: Cek gerakan dikurangi**

Di browser, emulasikan `prefers-reduced-motion: reduce`, lalu buka Kasir dan pindah ke Kas.
Expected:
- `getComputedStyle(el).animationName` bernilai `none` untuk kartu dan `dialog`;
- semua konten terlihat;
- indikator navbar pindah tanpa animasi geser.

- [ ] **Step 3: Jalankan semua pengecekan**

Run: `npm run cek && npm test && npm run build`
Expected: `0 ERRORS 0 WARNINGS`, semua test lolos (118 + 2), dan build `✔ done`.

- [ ] **Step 4: Perbarui bagian Verifikasi di spec**

Isinya: halaman mana saja yang sudah dilihat, dengan cara apa (Supabase lokal atau pratinjau), dan di lebar berapa.

- [ ] **Step 5: Commit**

```bash
git add -A static docs/specs
git commit -m "chore(ui): hapus font Axiforma lama dan catat verifikasi tema"
```

## Di luar plan ini (keputusan Arya)

- Push `feat/tema-brutal` dan branch `docs/rombak-pos-sveltekit` ke GitHub sebagai cadangan.
- Merge ke `main`.
- Memasang Docker atau Supabase lokal untuk verifikasi dengan data asli.
