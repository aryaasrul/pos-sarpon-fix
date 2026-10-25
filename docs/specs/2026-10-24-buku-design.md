# Desain — Buku di aplikasi baru

**Tanggal:** 2026-10-24
**Status:** diimplementasikan di branch `docs/rombak-pos-sveltekit` (lihat plan dan `docs/uji-buku-2026-10-25.md`); menunggu migration ke remote dan cutover. Koreksi dari pelaksanaan ada di bagian "Catatan pelaksanaan" di akhir dokumen.
**Terhadap:** [`2026-09-08-rombak-pos-sveltekit-design.md`](2026-09-08-rombak-pos-sveltekit-design.md) (D6, §9 cutover)

## 1. Masalah

Aplikasi lama menjual buku (tabel `books`, 48 baris). Aplikasi baru hanya menyiapkan
modelnya (D6: buku = `bahan` jenis `barang` + `produk` `harga_mode='tetap'` + resep satu
baris) tetapi tidak punya cara memakainya:

- tidak ada layar membuat buku, mengubah, atau menonaktifkannya;
- tidak ada cara mencatat buku masuk beserta harga beli dan kas keluar;
- penjualan buku berstok 0 tidak ditolak (aplikasi lama menolak);
- papan kasir tidak punya kategori Buku dan tidak menampilkan stok;
- 48 buku lama tidak punya jalur migrasi.

## 2. Keputusan pemilik

| # | Keputusan |
|---|---|
| B1 | Data buku: judul, harga beli, harga jual, stok; **penulis dan ISBN opsional** (ISBN unik bila diisi). Deskripsi dibuang. |
| B2 | Penjualan buku berstok kurang dari qty **ditolak**. Bean tetap boleh minus. |
| B3 | Satu form "Beli buku": tambah stok + catat harga beli + kurangi kas, satu RPC, idempoten. |
| B4 | Tab ketiga **Buku** di Katalog; chip **Buku** di kasir. Buku dinonaktifkan, tidak dihapus. |
| B5 | 48 buku lama dipindah lewat skrip impor sekali jalan; stok awal dari hitung fisik lewat opname. |

Pendekatan yang dipilih: **RPC khusus buku di atas model D6**. Ditolak: UI menulis langsung
ke tiga tabel (tidak atomik) dan tabel `buku` sendiri (mengembalikan percabangan
`item_type='book'` yang melahirkan bug lama).

## 3. Database (tiga migration baru)

- `bahan`: kolom `penulis text`, `isbn text`, keduanya nullable. Indeks unik parsial pada
  `isbn` hanya untuk baris `isbn is not null`. ISBN kosong (`''`) diperlakukan sebagai NULL.
- `stok_gerakan`: kolom `client_request_id uuid` nullable + unique, dipakai khusus pembelian
  buku untuk idempotensi (satu baris `beli` per pembelian, sama pola dengan
  `transaksi.client_request_id`).
- **`simpan_buku(p_judul, p_penulis, p_isbn, p_harga_beli, p_harga_jual, p_buku_id default null, p_aktif default null)`** (null = tidak berubah; saat membuat = aktif)
  — owner-only, `security definer`, guard `is distinct from`.
  - Buat: `bahan` (`jenis='barang'`, `satuan='pcs'`, `lacak_stok=true`), satu `bahan_harga`
    (harga beli awal wajib), `produk` (`harga_mode='tetap'`, `harga_tetap`), `resep_versi`
    + satu `resep_baris` (buku itu sendiri, jumlah 1). Satu transaksi database.
  - Ubah: judul, penulis, ISBN, harga jual (`produk.harga_tetap` diperbarui di tempat; riwayat
    harga jual historis sudah ada di snapshot `transaksi_item.harga_satuan`), harga beli (baris
    `bahan_harga` bertanggal hari ini, upsert), dan `aktif` pada `bahan` serta `produk`.
  - Tidak ada hapus.
- **`catat_pembelian_buku(p_buku_id, p_jumlah, p_harga_total, p_wadah_id, p_client_request_id)`**
  — owner-only. Menulis `stok_gerakan` jenis `beli`, `bahan_harga` baru (harga per
  eksemplar = total / jumlah), `kas_gerakan` kategori `belanja_bahan`. Kunci yang sama dua
  kali mengembalikan hasil lama tanpa menulis ulang.
- **`buat_transaksi`** (signature tidak berubah): untuk bahan `barang`, baris bahan dikunci
  (`for update`) lalu penjualan ditolak bila `stok < jumlah resep × qty`. Bean tidak berubah.
- **`v_buku`** (`security_invoker = true`): `produk_id, bahan_id, judul, penulis, isbn,
  harga_beli, harga_jual, stok, aktif`. `select` hanya untuk `authenticated`.
- Errcode baru mulai **P0019** (P0018 terpakai terakhir). Pesan penolakan stok: "Stok buku
  tidak cukup".
- Setiap function baru: `revoke … from public`, `revoke … from anon`, `grant … to authenticated`.

### pgTAP wajib

1. Kasir ditolak memanggil `simpan_buku` dan `catat_pembelian_buku`; pemanggil tak dikenal
   (JWT tanpa `sub`) juga ditolak.
2. Pembuatan atomik: kegagalan di tengah tidak meninggalkan `bahan`/`produk`/resep yatim.
3. ISBN ganda ditolak; dua buku tanpa ISBN diterima.
4. Pembelian dengan `client_request_id` sama dua kali = satu `stok_gerakan` + satu `kas_gerakan`.
5. Penjualan buku stok 0 ditolak; stok cukup menghasilkan tepat satu `stok_gerakan` jual.
6. Pengecekan kumulatif dalam satu panggilan (1 + 2 baris atas stok 2 ditolak). Dua penjualan
   bersamaan tidak bisa diuji pgTAP (satu koneksi); diuji manual dengan dua sesi `psql`.
7. `batalkan_transaksi` mengembalikan stok buku.
8. `v_buku` tidak terbaca `anon`; katalog hak akses (`13_hak_akses`) tetap hijau.
9. Seluruh test lama tetap hijau (khususnya `08`, `12`, `14_tanpa_trigger`).

## 4. Backend SvelteKit

- `src/lib/services/buku.ts`: `daftarBuku`, `simpanBuku`, `catatPembelianBuku`. Tipe
  database digenerate ulang (`npm run tipe:db`). Tanpa dependency baru.
- Validasi di route: angka finite, jumlah bilangan bulat positif, ID dan UUID valid,
  harga ≥ 0; penolakan pasti mengembalikan `pastiDitolak: true`.
- Semua action tulis khusus owner.

## 5. UI

- Tab **Buku** di Katalog. Navigasi tab dijadikan satu komponen `TabKatalog.svelte`
  (satu-satunya perapian yang ikut).
- `/katalog/buku`: daftar + pencarian judul/penulis/ISBN, badge stok, tombol Beli/Ubah (owner).
- `/katalog/buku/form`: tambah/ubah + Nonaktifkan/Aktifkan.
- `/katalog/buku/beli`: jumlah, total harga, wadah kas; UUID dibuat saat halaman dibuka,
  diganti setelah sukses.
- Kasir: kartu buku menampilkan "Stok: n", buku stok 0 nonaktif, qty keranjang dibatasi
  stok (kenyamanan saja), chip **Buku**, "Menu lainnya" tidak lagi memuat buku. Penolakan
  stok dari SQL = kesalahan pasti (keranjang bisa dikoreksi).
- HP: target sentuh ≥ 44px, huruf isian 16px, tanpa aturan CSS `form.flex.gap-2 input`
  (penyebab bug Tutup kasir), diuji di lebar 375px.

## 6. Skrip impor `tools/impor-buku-lama.mjs`

- Membaca ekspor CSV tabel `books` lama; tidak menyentuh database production.
- Login sebagai owner (env), memanggil `simpan_buku`. Memakai `@supabase/supabase-js` yang ada.
- **Dry-run default**; `--terapkan` baru menulis. Melaporkan ISBN ganda, judul kosong,
  ISBN string kosong, harga beli 0 (peringatan: HPP 0).
- Idempoten: ISBN atau judul yang sudah ada dilewati.
- Stok awal tidak diimpor; diisi lewat opname setelah hitung fisik.
- Dicoba di Supabase lokal sebelum dipakai ke remote.

## 7. Urutan kerja (tiap fase menunggu persetujuan)

1. DB: migration + pgTAP, hijau di lokal.
2. Backend: tipe, service, validasi route, vitest.
3. UI: tab Buku, form tambah/beli, perubahan kasir.
4. Jahit: uji browser lokal (375px, hilang respons pada form beli, jual sampai stok habis,
   batal), dry-run skrip impor.

Migration ke remote dijalankan pemilik lewat SQL Editor setelah hijau di lokal, lalu history
diselaraskan; hanya menyentuh objek aplikasi baru.

## 8. Risiko

| Risiko | Penjaga |
|---|---|
| Mengubah `buat_transaksi` | Signature tetap; test lama wajib hijau |
| Race dua penjualan atas stok terakhir | `for update` pada baris bahan + test no. 6 |
| Harga beli kosong → HPP kosong → produk hilang dari papan | `simpan_buku` mewajibkan harga beli |
| Kolom baru di tabel ledger `stok_gerakan` | Hanya kolom nullable; guard append-only dan hak akses tidak berubah, dibuktikan `13` dan `14` |

## 9. Di luar scope

Foto sampul, kategori buku, pemindai barcode ISBN, retur ke penerbit, diskon, impor CSV lewat
UI, penjualan buku dengan stok minus.

## 10. Hal yang perlu dipastikan saat plan

- Penyimpanan kunci idempotensi di `stok_gerakan.client_request_id` (usulan di atas)
  menambah kolom ke tabel ledger; alternatifnya tabel kunci terpisah. Plan memilih satu dan
  mencatat alasannya.
- Perilaku `p_buku_id` + `p_aktif` saat buku yang punya penjualan dinonaktifkan: riwayat
  transaksi tetap utuh (snapshot nama), hanya hilang dari papan.

## Catatan pelaksanaan (koreksi terhadap teks di atas)

- Migration ada tiga file: skema + `simpan_buku`, `catat_pembelian_buku`, penjaga stok di `buat_transaksi`.
- `v_buku` dan pencarian saat "ubah" dibatasi pada produk `kategori = 'buku'` dengan resep aktif
  (temuan review: bahan `barang` lain tidak boleh tampil atau bisa diubah sebagai buku).
  `catat_pembelian_buku` memvalidasi buku lewat `v_buku`.
- Kunci baris `for update` pada penjaga stok hanya untuk bahan `barang` yang `lacak_stok`
  (kunci pada barang tak terlacak seperti cup mengantrikan semua penjualan V60 dan berisiko deadlock).
- Kunci idempotensi pembelian disimpan di `stok_gerakan.client_request_id` (kolom nullable unik).
- Skrip impor: dry-run default; host tujuan dicetak; penulisan ke host non-lokal wajib
  `--yakin-host=<host>`; judul ganda dilewati hanya untuk baris tanpa ISBN.
- Temuan uji browser: (1) terjemahan error 23505 hanya untuk `bahan_isbn_unik`; (2) saat respons
  hilang, form beli dan form buku tetap di halaman (tidak diganti halaman error) agar kunci
  idempotensi tidak hilang. Seed lokal perlu menyelaraskan sequence identity (lihat catatan uji).
