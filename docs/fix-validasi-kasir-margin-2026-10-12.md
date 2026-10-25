# Perbaikan validasi kasir dan margin

Action kasir sekarang memeriksa bentuk array keranjang, item, ID produk/bean, qty integer positif dalam batas integer SQL, metode pembayaran, dan UUID sebelum RPC. Input tidak valid mendapat 400 dengan `pastiDitolak: true`, sehingga UI pembayaran dapat membuka koreksi tanpa menganggapnya sebagai hasil transaksi yang belum diketahui.

Form tambah produk sekarang memakai label dan satuan yang sama dengan pengaturan resep: **Kenaikan dari HPP (%)**. Angka 30 dikonversi menjadi 0.3 saat disimpan. Nama, kategori, mode harga, nilai finite, pembulatan positif, biaya nonnegatif, dan harga tetap turut divalidasi. Mode harga tetap tetap mendapat default untuk field turunan yang tidak ditampilkan.

Validasi ini tidak memverifikasi keberadaan ID di frontend; SQL/RLS tetap menentukan produk, bean, dan wadah yang boleh dipakai.

Verifikasi: 46 test otomatis mencakup kasus input salah, penolakan sebelum RPC, konversi persen, dan default harga tetap. Build berhasil; Node lokal tetap memunculkan peringatan versi Vite. Uji browser dan database nyata belum dilakukan. Pembatalan transaksi, tipe client database, serta panduan/cutover belum dikerjakan dalam perubahan ini.
