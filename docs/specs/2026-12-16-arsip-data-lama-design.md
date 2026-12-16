# Arsip data aplikasi lama — desain

**Tanggal:** 2026-12-16
**Status:** disetujui pemilik, menunggu plan
**Mengamandemen:** [`2026-09-08-rombak-pos-sveltekit-design.md`](2026-09-08-rombak-pos-sveltekit-design.md) — keputusan D2 dan §9 Cutover. Spec induk tidak diedit di tempat (mengikuti konvensi amandemen 2026-09-15).

## 1. Maksud

Aplikasi baru (SvelteKit) mulai dipakai berjualan dari nol. Data aplikasi lama tidak dipindah;
ia disimpan sebagai **backup yang bisa dibaca tapi tidak bisa diubah**, di database yang sama.
Dengan begitu `main` bisa di-merge dan di-deploy tanpa membawa angka lama yang rusak
(stok potong-dobel, QRIS tercatat cash, pengeluaran semua "Umum").

## 2. Keadaan produksi saat desain ditulis (dibaca 2026-12-16, hanya baca)

- Skema baru lengkap: 23 migration tercatat di remote, sama persis dengan `supabase/migrations/`.
- Tabel baru kosong, kecuali `kas_kategori` (14) dan satu baris `pengguna` owner untuk akun Arya
  (ditambahkan 2026-12-16 untuk uji tampilan).
- Tabel lama: `transactions` 564, `transaction_items` 1.608, `expenses` 958, `ingredients` 38,
  `menu_items` 7, `recipe_ingredients` 16, `books` **0** (spec buku menyebut 48; sekarang kosong),
  `app_settings` 2. Rentang transaksi 2025-08-03 s/d 2026-12-15.
- `anon` dan `authenticated` memegang hak penuh (SELECT, INSERT, UPDATE, DELETE, TRUNCATE,
  REFERENCES, TRIGGER) di kedelapan tabel lama.
- Function lama, semuanya `EXECUTE` untuk `anon` dan `authenticated`:
  `create_transaction(numeric, numeric, text, jsonb, text)` (SECURITY DEFINER),
  `decrement_ingredient_stock(integer, numeric)` (DEFINER),
  `decrement_book_stock(integer, integer)` (DEFINER),
  `trg_decrement_stock_on_sale()` (DEFINER, trigger di `transaction_items`),
  `generate_transaction_code()`.
- **Tabel lama tidak ada di stack lokal.** Migration repo hanya membuat skema baru; tabel lama
  berasal dari riwayat April yang hanya ada di remote.

## 3. Keputusan

| # | Keputusan | Alasan |
|---|---|---|
| A1 | D2 diubah: transaksi, pengeluaran, menu, bahan, resep, buku, dan setelan lama **diarsip di tempat** (tabel tetap di `public`, read-only). Tidak diekspor ke file, tidak dipindah ke tabel baru. | Pilihan pemilik ("1 aja"). Riwayat lama cukup sebagai backup; laporan baru mulai bersih. |
| A2 | Penguncian lewat **pencabutan hak** dalam satu file migration. | Paling sederhana. Pindah ke schema `arsip` hanya mengganti nama; trigger penolak tulis lebih rumit untuk hasil yang sama. |
| A3 | `authenticated` tetap memegang **SELECT** di tabel lama; `anon` kehilangan semua hak. | Backup tetap bisa dibaca (Dashboard Supabase, atau aplikasi lama dalam mode lihat); anon key publik tidak boleh membaca data penjualan. |
| A4 | `EXECUTE` kelima function lama dicabut dari `public`, `anon`, `authenticated`. | Function SECURITY DEFINER bisa menulis ke tabel lama walau hak tabel sudah dicabut. |
| A5 | Hak pada sequence milik tabel lama dicabut dari `anon` dan `authenticated`. | Tanpa ini `setval()`/`nextval()` masih bisa dipanggil (pola yang sama dengan `kunci_hak_akses`). |
| A6 | Setiap tabel lama diberi `comment` *"ARSIP aplikasi lama — read-only sejak <tanggal cutover>"*. | Orang yang membuka Dashboard tahu kenapa tabel itu tidak bisa diubah. |
| A7 | Migration **dijaga** dengan `to_regclass`/`to_regprocedure`: objek yang tidak ada dilewati. | Supaya `supabase db reset` lokal tetap jalan (tabel lama tidak ada di lokal). |
| A8 | Tidak ada baris yang dihapus atau diubah. `update_updated_at_column()` tidak disentuh. | Arsip harus utuh. Function itu generik; mencabutnya tidak perlu karena tabelnya sudah tak bisa ditulis. |
| A9 | Migration ke produksi dijalankan **pemilik** pada hari peralihan, bukan oleh agen. | Mengikuti kebiasaan seluruh migration sebelumnya; sejak saat itu aplikasi lama tidak bisa berjualan. |

## 4. Verifikasi

Docker/stack lokal belum terpasang, dan tabel lama memang tidak ada di lokal, jadi pgTAP lokal
tidak bisa membuktikan penguncian. Gantinya:

1. **Skrip cek hak** (hanya baca) `supabase/snippets/cek-arsip-tabel-lama.sql`: memakai
   `has_table_privilege`, `has_function_privilege`, dan `has_sequence_privilege`, mengembalikan
   satu baris per hak yang **seharusnya sudah dicabut** beserta nilainya. Sebelum penguncian
   semua bernilai `true` (RED); sesudahnya `false`, kecuali SELECT `authenticated` yang tetap
   `true`.
2. **Uji kering di produksi dalam transaksi yang di-rollback:** `begin;` → isi migration →
   skrip cek (harus GREEN) → `rollback;` → skrip cek lagi (harus kembali RED, membuktikan tidak
   ada yang tertinggal). GRANT/REVOKE di Postgres bersifat transaksional.
3. **Setelah dijalankan sungguhan** di hari peralihan: skrip cek harus GREEN, dan
   `select count(*) from transactions` sebagai `authenticated` tetap mengembalikan 564.

## 5. Urutan hari peralihan (menggantikan §9 spec induk)

1. **Sebelum hari-H:** susun 7 produk dan resep versi 1 di aplikasi baru (boleh beberapa hari
   sebelumnya; tidak mengganggu aplikasi lama).
2. Toko berhenti mencatat di aplikasi lama.
3. Hitung fisik: timbang setiap lot bean yang masih ada, hitung buku, hitung uang laci, cek saldo
   rekening/QRIS.
4. Input master di aplikasi baru: lot bean + stok awal (opname), bahan non-bean + harga, buku,
   wadah kas + `saldo_awal`.
5. Pemilik menjalankan migration arsip di SQL Editor, lalu `migration repair --status applied`
   untuk versinya. **Sejak langkah ini aplikasi lama tidak bisa mencatat penjualan.**
6. Jalankan skrip cek hak → harus GREEN.
7. Merge ke `main`, deploy, arahkan domain ke aplikasi baru.
8. Buka shift pertama dan catat satu transaksi uji kecil; batalkan bila perlu.

Langkah 1–4 dan 7–8 adalah kerja pemilik lewat aplikasi; yang dibangun di proyek ini hanya
migration, skrip cek, dan dokumen runbook.

## 6. Bukan bagian dari pekerjaan ini

- Memindahkan riwayat transaksi/pengeluaran ke tabel baru (dibahas, ditolak pemilik).
- Ekspor CSV, menghapus tabel lama, fitur "lihat arsip" di aplikasi baru.
- Mengubah aplikasi lama (repo lama) agar menampilkan pesan read-only.
- Konfigurasi domain/Vercel.

## 7. Risiko

| Risiko | Mitigasi |
|---|---|
| Migration dijalankan sebelum data master siap → toko tidak bisa berjualan di mana pun | Runbook menaruh penguncian di langkah 5, setelah input master |
| Ada function/objek lama lain yang bisa menulis dan terlewat | Skrip cek mendaftar semua function `public` yang menyentuh tabel lama; reviewer memeriksa daftar §2 terhadap katalog saat eksekusi |
| Aplikasi lama yang masih ter-deploy menampilkan galat saat dicoba menyimpan | Diterima; domain dipindah di langkah 7 |
