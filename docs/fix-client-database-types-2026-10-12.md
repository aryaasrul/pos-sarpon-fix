# Client Supabase memakai tipe database

Client SSR, `App.Locals.supabase`, dan alias `Db` untuk service sekarang memakai schema database yang sama. Tipe generated diperbarui dari database lokal sehingga RPC `simpan_bahan_non_bean` dan `simpan_resep_baru` ikut diperiksa compiler.

Generator SQL tidak mengekspresikan nullability parameter RPC. `DbSchema` di `src/lib/server/supabase.ts` memperluas hanya parameter yang menerima NULL menurut migration, termasuk catatan, metadata lot bean, serta harga/ukuran kemasan saat hanya mengubah nama bahan. File generated tidak diberi perubahan nullability manual, sehingga regenerasi berikutnya tetap aman.

Pemaksaan tipe ganda pada relasi query riwayat, kas, dan resep dihapus. Penyimpanan produk tidak lagi menggunakan `as never`; kontraknya tidak menawarkan ID eksplisit pada kolom GENERATED ALWAYS. Peran sesi diperiksa sebagai owner/kasir sebelum diteruskan. Hasil view stok yang tidak memiliki identitas bahan ditolak dengan error jelas, bukan dipaksa menjadi non-null.

Verifikasi: `npm run cek` menghasilkan 0 error/0 warning; 54 test lulus. Test kontrak memakai `@ts-expect-error` untuk memastikan typo tabel/RPC/kolom dan ID RPC berbentuk string ditolak compiler, serta memastikan parameter nullable tetap diterima. Build berhasil; peringatan Node lokal 22.11.0 di bawah syarat Vite 22.12+ masih ada.

Tidak ada perubahan schema atau migration remote. Sisa pekerjaan: uji integrasi browser/database nyata, pemulihan pembayaran setelah browser ditutup paksa, panduan aplikasi baru, dan persiapan deploy/cutover. Tipe generated untuk hasil RPC berbentuk JSON belum menjadi validasi runtime; beberapa hasil JSON dan kolom text dengan CHECK masih memakai tipe domain manual.
