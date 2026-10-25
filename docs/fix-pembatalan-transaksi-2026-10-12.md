# Pembatalan transaksi dari riwayat

Halaman riwayat menyediakan form pembatalan untuk owner pada transaksi yang belum dibatalkan. Form menampilkan nomor dan nominal transaksi, meminta alasan, serta konfirmasi bahwa stok dan kas akan dikoreksi. Tombol dikunci selama pengiriman.

Action server memeriksa peran owner, ID integer positif, alasan nonkosong, dan konfirmasi sebelum memanggil service `batalkanTransaksi`. Service memanggil RPC `batalkan_transaksi` yang sudah ada; tidak menghapus atau mengubah ledger secara langsung. RPC mengoreksi stok/kas dan mempertahankan catatan transaksi, serta menolak pembatalan ganda. Saat berhasil, data riwayat dimuat ulang dan status dibatalkan ditampilkan. Saat RPC menolak, pesan kesalahan dan alasan dipertahankan.

Verifikasi: 53 test lulus, termasuk 7 test baru untuk pembatasan peran, input/konfirmasi, kontrak RPC, dan penanganan kegagalan. Build berhasil. Database produksi tidak diubah dan belum ada transaksi nyata yang dibatalkan. Uji integrasi browser/database serta pgTAP masih perlu dijalankan sebelum cutover.
