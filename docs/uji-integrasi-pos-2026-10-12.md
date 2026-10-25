# Uji integrasi POS lokal

## Hasil

31 pemeriksaan HTTP terhadap aplikasi SvelteKit dan Supabase lokal lulus. Pengujian memakai akun seed owner/kasir, cookie sesi SSR nyata, form actions, dan pembacaan ledger PostgreSQL untuk memeriksa hasil. Skrip: `tools/verify-local-pos.mjs`.

- Pengguna anonim diarahkan ke login; owner dan kasir dapat login.
- Halaman kasir, riwayat, shift, stok, kas, tutup kas, laporan, dan laporan per lot dapat dimuat owner.
- Kasir ditolak membaca laporan owner dan tidak mendapat form pembatalan di HTML riwayat.
- Shift dapat dibuka/ditutup melalui action HTTP. Shift awal lokal dikembalikan ke kondisi terbuka setelah pengujian.
- Penjualan Kopi Susu dengan lot Kenya berhasil dan memotong stok 18 gram sekali.
- Mengabaikan hasil request pertama lalu mengirim snapshot dan UUID yang sama menghasilkan satu transaksi, satu gerakan kas penjualan, dan tidak memotong stok lagi.
- Kasir ditolak membatalkan; owner dapat membatalkan dengan alasan/konfirmasi; pembatalan kedua ditolak.
- Pembatalan mengembalikan stok dan saldo wadah audit. Rekonsiliasi saldo fisik nol menghasilkan selisih nol.
- Laporan tetap dapat dimuat setelah pembatalan.

277 test pgTAP dalam 20 file lulus pada database audit lokal, termasuk 4 assertion regresi baru untuk laporan per lot.

## Bug yang ditemukan dan diperbaiki

Halaman `/laporan/lot` sebelumnya menghasilkan 500 ketika RPC dipanggil sebagai owner dan ada lot bean. `SUM(transaksi_item.qty)` menghasilkan `bigint`, sedangkan kolom `gelas` dalam `RETURNS TABLE` bertipe `numeric`. Test lama hanya memeriksa fungsi tersedia dan akses kasir ditolak, sehingga tidak menjalankan hasil laporan sebagai owner.

Migration baru `supabase/migrations/20261012061208_perbaiki_tipe_gelas_untung_per_lot.sql` mengubah agregat menjadi `sum(ti.qty)::numeric`, mempertahankan signature serta guard/grant owner. Test regresi berhasil mereproduksi error sebelum perbaikan, lalu lulus sesudahnya. File SQL diterapkan hanya pada Supabase lokal dan database audit lokal.

**Update: migration baru sudah diterapkan pengguna pada remote `rnohilsczuqdcsquhpmp`.** Checksum isi fungsi remote cocok dengan file repo setelah normalisasi whitespace; SECURITY DEFINER dan search_path tetap sesuai, anon tidak mendapat EXECUTE, authenticated mendapat EXECUTE dengan guard owner di fungsi. History version `20261012061208` diselaraskan sebagai applied melalui CLI, tanpa menjalankan ulang SQL. `db push` langsung masih memerlukan rekonsiliasi 5 history April remote-only. Uji HTTP yang dijelaskan dalam laporan ini tetap dilakukan hanya di lokal; tidak ada transaksi uji yang dibuat di remote.

## Batas pengujian

Pengujian HTTP/database dilanjutkan dengan browser Brave yang terhubung pada 12 Oktober 2026. Login owner lokal, pencarian kosong/tidak ditemukan, tambah produk, dialog pembayaran, dan pemilihan wadah audit berhasil. Saat submit, kontrol jumlah, wadah, dan tombol simpan terlihat disabled. Transaksi `TRX-20261012-000005` tersimpan Rp18.000 dan keranjang kembali kosong.

Owner berhasil membatalkan transaksi tersebut dengan alasan dan checkbox konfirmasi. UI menampilkan pesan stok/kas dikoreksi, status dibatalkan, dan form pembatalan hilang. Laporan menampilkan pendapatan Rp0; laporan per lot berhasil dimuat. Verifikasi koreksi ledger langsung untuk transaksi UI ini belum diulang; pemeriksaan ledger HTTP sebelumnya tetap terpisah.

Browser juga memverifikasi dialog pembayaran dapat ditutup tanpa menghapus keranjang, lalu kuantitas dapat dikurangi sampai nol. Uji kasir di browser tidak dapat diteruskan dalam sesi yang sama karena aplikasi tidak menyediakan kontrol keluar sesi: mengunjungi `/masuk` ketika owner sudah aktif langsung diarahkan kembali ke kasir. Batas akses kasir tetap telah diuji melalui HTTP, tetapi ini adalah celah UX yang perlu ditambahkan sebelum penggunaan bersama di perangkat kasir.

Skenario respons diabaikan memverifikasi idempotency backend. Test domain/unit memverifikasi snapshot retry. Penguncian kontrol saat submit dan dialog pembayaran berhasil diamati di browser, tetapi jaringan putus, retry UI, keyboard/fokus, dan mobile belum diuji. Snapshot pembayaran belum persisten setelah penutupan paksa browser.

Catatan transaksi uji lokal dibatalkan dan dipertahankan di ledger; wadah audit `800393053` memiliki saldo nol. Data produksi tidak diubah. Database audit tidak di-reset. Server dev tetap berjalan pada `http://127.0.0.1:5173` dan memakai Supabase lokal `http://127.0.0.1:54321`.

## Pemeriksaan UI yang masih perlu

1. Masuk sebagai kasir, kurangi produk, dan tutup dialog pembayaran; alur tambah/pilih wadah/simpan sudah diuji sebagai owner.
2. Hilangkan respons pembayaran setelah commit; pastikan dialog tetap ada, keranjang/wadah terkunci, lalu Coba lagi menyelesaikan pesanan yang sama tanpa duplikasi.
3. Uji penolakan pasti (stok tidak cukup); pastikan keranjang bisa dikoreksi.
4. Tambahkan kontrol keluar sesi, lalu uji pembatalan melalui browser sebagai kasir dan validasi alasan/konfirmasi wajib; alur sukses owner dan perubahan status sudah diuji.
5. Periksa tampilan, keyboard/fokus, mobile, dan tutup kas; laporan per lot sudah berhasil tampil.
