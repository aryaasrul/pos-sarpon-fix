# Tema Minimalism-Brutalism — Spec Implementasi

Tanggal: 16 Desember 2026 · Branch: `feat/tema-brutal`
Sumber desain: FigCraft `terang-kasir-brutal.figcraft` (28 frame, disetujui Arya 16 Des 2026).

## Tujuan
Mengganti tampilan aplikasi SvelteKit ke tema minimalism-brutalism dengan unsur maskot
toko, plus animasi ease-in-out, hover, dan efek tekan. **Tidak mengubah logic, data, route,
atau database.**

## Non-goal
- Tidak menambah fitur, data, atau field baru (mis. banner "penjualan hari ini" di kasir
  tidak dibuat karena datanya tidak ada di halaman kasir).
- Tidak menambah dependency npm. Font dan ikon disimpan sebagai file statis.

## Token
| Token | Nilai | Pakai |
|---|---|---|
| tinta | `#111111` | teks, border, bayangan |
| kertas | `#FFF4DC` | latar halaman |
| sage | `#7E9470` (gelap `#5F7454`) | aksi uang, sukses, fokus |
| mustard | `#E8C96A` | aktif/sorotan |
| khaki | `#DDB47C` | aksen |
| kopi | `#6B5638` | teks sekunder |
| buku | `#4A70B0` | aksen buku |
| peringatan | `#E0663A` (teks `#C2502A`) | galat, hapus |
| nonaktif | `#EFE6D2` / placeholder `#9A9284` | |

- Border 3px tinta, sudut 0, bayangan keras `4px 4px 0` (tanpa blur).
- Font: Plus Jakarta Sans (judul, angka, teks) dan JetBrains Mono (label, tombol, harga
  kecil). Keduanya variable TTF, lisensi OFL, di `static/font/`.
- Ikon: Lucide (ISC), stroke 2.5 square/miter, digambar ulang di `Ikon.svelte`.

## Cara penerapan
1. `src/app.css`: override token Tailwind 4 (`--color-stone-*`, `--color-red-*`,
   `--color-green-*`, `--radius-*`, `--shadow-sm`, font) sehingga utility yang sudah
   dipakai di halaman otomatis ikut tema; plus aturan global untuk kartu, input, select,
   textarea, details, dialog, tautan-tombol.
2. Komponen dasar: `Tombol`, `Kolom`, `Pesan`, `TabKatalog`, `Ikon`.
3. Layout `(app)`: navbar **tab terangkat** (pilihan B) dengan 5 menu yang sudah ada di kode
   (Kasir, Katalog, Kas, Laporan, Dasbor); indikator mustard bergeser antar menu.
4. Halaman dengan `<style>` sendiri (kasir, masuk, kas, dll.) disesuaikan.
5. Maskot: halaman Masuk dan keadaan kosong.

### Keputusan yang diambil Claude (cek saat review)
- Navbar 5 menu (slicing 4 menu): pola sama, lebar slot 1/5.
- Halaman yang tidak ada di slicing (Shift, Kas, Stok, Lot, Resep, Riwayat, Bahan
  non-bean, Beli buku) memakai komponen dan token yang sama tanpa layout khusus.

## Animasi (semua `cubic-bezier(.65,0,.35,1)` ease-in-out)
- Hover tombol/kartu interaktif: naik `-2px,-2px`, bayangan `6px` (160ms).
- Tekan (`:active`): turun `+3px,+3px`, bayangan `1px` (90ms).
- Pindah halaman: View Transitions API (`onNavigate`), konten fade + naik 8px (220ms).
- Navbar: indikator mustard meluncur ke menu aktif, ikon terangkat (260ms).
- Dialog/sheet: backdrop fade, panel naik dari bawah (260ms).
- Daftar/kartu: muncul bertahap (stagger 40ms, maks 8 item).
- Pesan: masuk geser dari atas.
- `prefers-reduced-motion`: semua animasi dimatikan (aturan sudah ada, dipertahankan).

## Verifikasi
Per 16 Des 2026 (plan `docs/plans/2026-12-16-tema-brutal.md`):

- `npm run cek` 0 error/warning, `npm test` 120/120 (termasuk `src/lib/ui/ikon-data.test.ts`
  yang memastikan setiap nama ikon terdaftar), `npm run build` berhasil.
- **Masuk**: dicek di browser dengan server dev biasa.
- **Halaman setelah login**: Supabase lokal belum berjalan (Docker belum terpasang), jadi
  dicek lewat halaman pratinjau sementara berisi data contoh (tidak di-commit):
  Kasir (+ bar total, sheet pesanan), Katalog Produk, Bahan & bean, Bahan non-bean, Buku,
  Beli buku, Form buku, Resep, Kas, Catat pengeluaran, Tutup kasir, Shift, Dasbor,
  Untung per lot, Riwayat (+ form pembatalan), Detail stok.
- Lebar 375 px dan 1280 px untuk semua halaman di atas. Lebar 320 px dengan teks panjang,
  nominal Rp 11 digit, dan form galat untuk semua halaman Task 2–4: tidak ada scroll horizontal.
- Gerakan dikurangi: isi aturan `@media (prefers-reduced-motion: reduce)` dari CSSOM diterapkan
  paksa. Hasilnya animasi `none`, opacity 1, transisi indikator 0s, dan tidak ada animasi berjalan.
  Emulasi media asli tidak tersedia di alat browser yang dipakai.
- **Belum**: uji dengan data asli Supabase, dan uji di perangkat HP sungguhan.
- Halaman Laporan dan Stok (indeks) hanya diubah blok `<style>`-nya. Keduanya belum dilihat
  di browser dengan data.
