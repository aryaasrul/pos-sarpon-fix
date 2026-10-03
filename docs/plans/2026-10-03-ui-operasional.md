# Penyempurnaan UI operasional

Tampilan tetap mengikuti aplikasi lama: Axiforma, kartu putih mendatar, formulir abu-abu, dan navbar gelap transparan. Navbar menjadi lima menu berlabel: Kasir, Katalog, Kas, Laporan, Dashboard. Dashboard hanya berisi status shift, stok, dan riwayat; keuangan dipindahkan ke Kas.

- `/kas/pengeluaran`: form biaya operasional/persediaan, terpisah dari modal/prive dan transfer. Pembelian bean tetap melalui katalog agar stok dan kas dicatat bersama.
- `/katalog/bahan/non-bean`: owner menambahkan nama, satuan resep, isi kemasan, harga total, dan tanggal berlaku. SQL mengubah harga kemasan menjadi harga satuan. Mengubah nama dapat dilakukan tanpa membuat harga nol. Harga tanggal lama tidak ditimpa. Form ini mengelola harga HPP, bukan pembayaran pembelian.
- Editor resep menampilkan HPP/harga jual resep tersimpan dari SQL, harga satuan bahan, serta pengaturan biaya lain, persentase kenaikan, dan pembulatan. Bahan tanpa harga tidak dianggap gratis atau ditampilkan sebagai menu Rp0.

## Perubahan kontrak resep

Satu produk kini dapat memiliki beberapa versi resep pada tanggal yang sama. Constraint unik `(produk_id, versi)` tetap berlaku; pemilihan resep aktif diurutkan berdasarkan tanggal lalu nomor versi. Snapshot transaksi dan referensi versi lama tetap dipertahankan. RPC menyimpan versi dan seluruh baris dalam satu transaksi dengan penguncian produk, sehingga kegagalan tidak meninggalkan versi parsial.

Migration `20261003031322_kelola_bahan_non_bean.sql` diterapkan dan diuji pada Supabase lokal. Belum diterapkan ke remote; frontend baru memerlukan migration ini pada database yang digunakan.

## Verifikasi

Pemeriksaan Svelte, build, tes form, serta pgTAP bahan/resep dan suite database dijalankan. Pengujian database dilakukan dalam transaksi rollback dan database uji terpisah, karena database lokal yang sudah berisi data contoh berbenturan dengan fixture suite lama. Browser otomatis tidak tersedia untuk pemeriksaan visual HP.
