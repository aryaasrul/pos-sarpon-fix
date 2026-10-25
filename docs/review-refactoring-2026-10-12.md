# Review refactoring POS — 12 Oktober 2026

Ya, refactoring belum selesai sebagai aplikasi pengganti yang siap dipakai produksi. Namun fondasinya sudah jauh: halaman login, kasir, katalog, stok, shift, kas, dan laporan sudah tersedia di SvelteKit. Pekerjaan yang tersisa terutama penuntasan alur operasional, ketahanan terhadap kegagalan, dan cutover ke aplikasi baru.

Review ini membaca implementasi baru, konfigurasi, spec, serta migration terkait transaksi. Ini bukan audit menyeluruh aplikasi lama atau database produksi. Tidak ada kode aplikasi maupun database yang diubah.

## Blocking sebelum dipakai berjualan

### 1. Retry pembayaran bisa menghapus keranjang yang belum tercatat — prioritas tinggi

**Status perbaikan:** sudah diperbaiki pada sesi ini. Pengiriman pertama membuat snapshot items, metode pembayaran, dan UUID. Selama hasil belum pasti, kontrol keranjang/pembayaran terkunci, retry mengirim snapshot yang sama, dan navigasi dijaga lewat `beforeNavigate`. Error jaringan tidak lagi menerapkan action error yang mengganti halaman. Penolakan SQL yang pasti membuka koreksi; konflik unique tetap dianggap belum pasti karena bisa berasal dari request paralel yang berhasil.

Verifikasi setelah perbaikan: 22 test lulus dan svelte-check 0 error/0 warning. Test mencakup snapshot retry saat input berubah, klasifikasi error, serta respons action kasir. Snapshot masih berada dalam memori halaman; penutupan paksa browser dapat menghilangkannya. Uji gangguan jaringan di browser dan database nyata belum dilakukan.

Lokasi: `src/routes/(app)/kasir/+page.svelte:16`, `:35`, `:50`, `:147`; `supabase/migrations/20260911141313_rpc_buat_transaksi.sql:82`.

Kunci idempotensi dibuat saat halaman dibuka dan diganti setelah frontend menerima hasil berhasil. SQL sengaja mengembalikan transaksi lama bila kunci yang sama dipakai lagi, meskipun isi keranjang atau metode pembayaran berubah.

Contohnya: pesanan A sebenarnya tersimpan, tetapi responsnya gagal diterima karena jaringan. Kasir mengubah keranjang menjadi B lalu mengirim lagi. Kuncinya masih sama; SQL mengembalikan transaksi A, sementara UI menampilkan berhasil dan mengosongkan B. Pesanan B tidak tercatat.

Yang perlu dituntaskan: simpan snapshot pesanan yang sedang dicoba, retry snapshot itu dengan kunci yang sama, dan jangan menganggap keranjang yang sudah berubah sebagai retry. Sekadar mengganti UUID pada setiap perubahan juga berisiko membuat transaksi ganda bila A ternyata sudah tersimpan. Perlu alur pemulihan untuk hasil pembayaran yang belum diketahui.

### 2. Pembatalan transaksi belum tersambung ke aplikasi baru — gap operasional

Lokasi: `src/routes/(app)/riwayat/+page.server.ts:4`, `src/lib/services/transaksi.ts:28`, `src/routes/(app)/riwayat/+page.svelte:25`.

Database sudah menyediakan RPC `batalkan_transaksi` beserta test. Frontend baru hanya membaca riwayat dan menampilkan status dibatalkan; belum ada service/action/form yang memanggil pembatalan. Saat transaksi salah input, owner belum bisa memperbaikinya melalui aplikasi baru. Sambungkan alur yang sudah dirancang sebelum cutover bila pembatalan diperlukan dalam operasional.

### 3. Deploy masih menargetkan aplikasi lama — pekerjaan cutover, bukan bug yang harus langsung diubah

Lokasi: `vercel.json:2`, `svelte.config.js:6`, bagian cutover dalam `docs/specs/2026-09-08-rombak-pos-sveltekit-design.md`.

SvelteKit sudah memakai adapter Vercel, tetapi konfigurasi root masih menetapkan build kosong, output root, dan framework null. Deploy dengan konfigurasi ini belum menjalankan build aplikasi baru. Ini konsisten dengan README yang menyatakan aplikasi lama masih dipakai berjualan.

Sebelum mengalihkan produksi, tuntaskan arsip data lama, master bahan/produk/resep, stok awal berdasarkan timbang fisik, saldo awal kas, lalu konfigurasi deploy aplikasi baru. Keberadaan halaman tahap 1–4 tidak membuktikan cutover sudah dilakukan. Review lokal ini tidak memverifikasi keadaan remote.

## Minor dan ketahanan kode

### 4. Validasi payload kasir belum aman terhadap bentuk JSON yang salah

Lokasi: `src/routes/(app)/kasir/+page.server.ts:24` dan `:29`.

`JSON.parse` hanya memastikan sintaks JSON valid. Payload `items=null` lolos parsing lalu menyebabkan akses `items.length` melempar error di luar blok penanganan RPC, sehingga menghasilkan 500. Objek JSON juga tidak ditolak secara eksplisit sebelum RPC.

Tambahkan pemeriksaan array dan bentuk setiap item, ID valid, qty bilangan bulat positif, serta wadah dan UUID valid. SQL tetap menjadi penjaga terakhir; validasi route membuat kesalahan pengguna mendapat respons 400 yang jelas. Action resep sudah memiliki pemeriksaan bentuk yang lebih baik dan bisa dijadikan acuan konsistensi.

### 5. Tipe database yang sudah di-generate belum dipakai untuk client

Lokasi: `src/lib/server/supabase.ts:5`, `src/hooks.server.ts:8`, `src/lib/types/db.ts`.

Alias `Db` masih `SupabaseClient` tanpa parameter `Database`, dan pembuatan client juga belum memakai tipe schema. Akibatnya compiler tidak banyak membantu menemukan nama tabel, kolom, atau kontrak RPC yang salah; banyak hasil query dipaksakan melalui `as`/`as unknown as`.

Gunakan tipe schema pada client dan locals, lalu kurangi assertion secara bertahap. Ini lebih berguna untuk keamanan refactoring daripada sekadar menambah tipe manual pada hasil query.

### 6. Input margin tidak konsisten antarform

Lokasi: `src/routes/(app)/katalog/produk/+page.svelte:49`, `src/routes/(app)/katalog/produk/+page.server.ts:26`, `src/routes/(app)/katalog/produk/[id]/resep/+page.server.ts:63`.

Form tambah produk memakai pecahan `0.3` untuk 30%, sedangkan pengaturan harga resep menerima persen dan membaginya 100. Pemilik bisa mengisi angka 30 saat membuat produk karena terbiasa dengan form pengaturan harga, sehingga memperoleh kenaikan harga yang berbeda jauh atau ditolak oleh batas database. Samakan satuan input dan label. Pemeriksaan nilai finite dan enum mode di action tambah produk juga belum seketat action pengaturan harga.

### 7. Panduan dan dependency masih membawa fase lama

Lokasi: `README.md` bagian setup/build Android; `package.json` bagian scripts/dependencies.

README utama masih menjelaskan vanilla JS, menjalankan `npx serve`, mengisi konfigurasi di `js/api.js`, dan menganggap `npm run build` menyalin ke `www`. Script itu sekarang menjalankan Vite. Capacitor dan script sync masih ada, sementara spec menyatakan Android dipensiunkan. Pertahankan panduan legacy bila masih diperlukan, tetapi beri panduan SvelteKit yang jelas dan tandai perbedaan kedua fase agar orang tidak menjalankan prosedur yang salah.

## Hal yang sudah baik

- Pemisahan `services`, `domain`, `routes`, dan `ui` sudah jelas. Service umumnya menerima client dari locals sehingga sesi pengguna ikut dibawa.
- Perhitungan HPP/harga dan pencatatan stok/kas utama ditempatkan di SQL/RPC, bukan disalin ke frontend.
- Resep memakai versi baru; perubahan resep tidak menimpa versi lama.
- Schema memiliki migration serta suite pgTAP untuk transaksi, stok, kas, hak akses, dan laporan. Backend sudah lebih matang daripada kelengkapan beberapa alur UI.
- Form resep dan bahan non-bean sudah memiliki validasi serta test khusus, termasuk penolakan akses kasir untuk pengelolaan bahan.

## Hasil verifikasi dan batasnya

- `npm run cek`: 0 error dan 0 warning.
- `npm test`: 16 test lulus dalam 3 file.
- `npm run build`: berhasil, adapter Vercel selesai.
- Build memperingatkan Node lokal 22.11.0 berada di bawah syarat Vite untuk seri Node 22, yaitu 22.12+. Selaraskan runtime pengembangan/build.
- pgTAP tidak dijalankan dalam review ini. Login, penjualan melalui browser, kegagalan jaringan, serta deploy dan database remote belum diuji. Test frontend yang lulus belum mencakup kasus retry pembayaran di atas.

## Urutan penyelesaian yang disarankan

1. Bereskan identitas pesanan dan pemulihan retry pembayaran, lalu verifikasi skenario respons hilang.
2. Perketat validasi kasir dan samakan satuan margin.
3. Sambungkan pembatalan transaksi yang sudah tersedia di backend.
4. Pakai tipe database pada client dan rapikan panduan dua aplikasi.
5. Jalankan pgTAP serta uji alur login → buka shift → jual → batal → tutup kas → laporan, kemudian persiapkan cutover.

Kesimpulannya: arah arsitektur sudah baik dan implementasi baru sudah bisa dibangun. Yang membuatnya belum selesai adalah jaminan alur jual yang aman, beberapa sambungan frontend–backend, dan transisi operasional ke produksi.
