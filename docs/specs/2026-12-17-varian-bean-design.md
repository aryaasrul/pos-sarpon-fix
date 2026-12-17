# Varian bean, daftar bean per menu, dan ubah lot — Design

Tanggal: 2026-12-17 · Status: draf, menunggu persetujuan Arya

## 1. Maksud

Di aplikasi baru, setiap lot bean yang stoknya > 0 otomatis muncul di **semua** menu kopi dengan
takaran yang sama (slot bean di resep, saat ini 18 g). Akibatnya sekarang Kasir menawarkan
"Manual Brew — Bajawa" dan "Es Kopi Susu — Bajawa", padahal di sistem lama Bajawa hanya untuk
Black dan White, dan takaran Manual Brew berbeda per bean (14–25 g).

Arya ingin perilaku sistem lama: **setiap menu punya daftar bean yang boleh dipakai, masing-masing
dengan takarannya**, dan daftar itu bisa diubah kapan saja (mis. bean baru untuk Es Kopi Susu).
Lot bean juga harus bisa diubah setelah disimpan, seperti form "Ubah Bean" di sistem lama.

## 2. Tujuan, non-tujuan, anti-tujuan

**Tujuan**
- Varian bean: nama + jenis (Espresso / Filter / Lainnya), bisa ditambah, diubah, dinonaktifkan.
- Setiap lot bean wajib punya varian; pembelian ulang bean yang sama memilih varian yang sama.
- Daftar bean per menu: (menu, varian, takaran gram), bisa ditambah/diubah/dihapus kapan saja.
- Kasir hanya menawarkan menu × lot yang variannya ada di daftar menu itu dan stok lot > 0.
- HPP, harga jual, dan potongan stok memakai takaran dari daftar menu, bukan dari slot resep.
- Form Ubah lot: nama, varian, roaster, proses, tanggal roast, harga per gram, aktif.

**Non-tujuan**
- Reguler / seasonal specialty (tidak ada di sistem lama).
- Membawa bean atau daftar menu dari sistem lama. Daftar dimulai kosong; Arya mengisinya.
- Riwayat versi daftar bean per menu (sistem lama juga tidak berversi).

**Anti-tujuan** (gagal walau "jalan")
- Kombinasi menu × bean yang tidak terdaftar bisa terjual lewat RPC langsung.
- Mengubah harga lot mengubah HPP transaksi yang sudah terjadi.
- Mengubah atau menghapus data yang membuat laporan lama rusak.

## 3. Pendekatan

Dipertimbangkan:
- **A. Jenis + takaran di lot** — lot otomatis masuk semua menu sejenis. Ringan, tetapi tidak bisa
  membatasi di dalam satu jenis (Bajawa tetap muncul di Es Kopi Susu).
- **B. Daftar varian per menu (dipilih Arya)** — persis sistem lama; dikaitkan lewat varian, bukan
  lot, supaya pembelian ulang langsung terkait tanpa pengaturan ulang.
- **C. A + pembatasan opsional** — paling fleksibel, paling banyak dibangun.

Arya memilih **B**, dengan syarat daftar bisa diubah kapan saja.

## 4. Rancangan

### 4.1 Data

- **Tabel baru `bean_varian`**: id, nama (unik, tidak peka huruf besar/kecil), jenis ∈
  `espresso | filter | lainnya`, aktif, dibuat_pada. Master data, owner menulis, terautentikasi
  membaca (pola `kas_wadah`).
- **`bahan.varian_id`** → `bean_varian(id)`, wajib untuk `jenis = 'bean'`, null untuk lainnya.
  Menggantikan kolom teks bebas `kelompok` sebagai pengelompok lot.
- **Tabel baru `menu_bean`**: produk_id → produk, varian_id → bean_varian, gram > 0,
  unik (produk_id, varian_id). Hanya untuk produk yang resep aktifnya punya slot bean.
- Slot bean di resep tetap ada sebagai penanda "menu ini memakai bean"; `jumlah`-nya tidak lagi
  dipakai untuk HPP atau stok.
- **Arti varian nonaktif (keputusan Claude):** varian tidak muncul lagi di pilihan form pembelian,
  stok awal, ubah lot, dan daftar bean menu; RPC menolak `p_varian_id` nonaktif untuk lot baru dan
  untuk baris menu baru. Lot yang sudah ada tetap bisa dijual sampai stoknya habis atau lotnya
  sendiri dinonaktifkan — sakelar jual adalah `bahan.aktif` milik lot, bukan status varian.
  Baris `menu_bean` yang sudah ada tidak dihapus.

**Migrasi data yang ada (keputusan Claude):** buat varian "Bajawa" (Espresso) dan pasang ke lot
Bajawa (satu-satunya lot di production). Lot bean lain tidak ada. `menu_bean` mulai kosong, jadi
setelah migrasi menu kopi tidak muncul di Kasir sampai Arya menambahkan varian ke menunya.
Nilai `kelompok` yang ada dibiarkan (laporan lama masih membacanya) tetapi tidak diisi lagi.

### 4.2 Aturan harga dan stok

Takaran bean untuk (produk, lot) = `menu_bean.gram` untuk (produk, varian lot). Dipakai di:
- `hitung_hpp(produk, lot, tanggal)` — bagian bean = takaran × `harga_bahan(lot, tanggal)`;
  kombinasi tidak terdaftar → NULL (bukan 0), sama seperti harga yang belum diisi.
- `v_harga_produk` — produk berslot bean × lot aktif stok > 0 **yang variannya terdaftar** di
  `menu_bean` produk itu.
- `buat_transaksi` — tolak kombinasi tidak terdaftar dengan errcode baru, pesan menyebut menu dan
  bean; potongan stok bean = takaran `menu_bean` × qty (bukan `resep_baris.jumlah`).

HPP transaksi lama tidak berubah karena sudah tersimpan di `transaksi_item.hpp_satuan`.
Daftar tidak berversi: mengubah takaran berlaku untuk penjualan berikutnya.

### 4.3 Operasi (RPC owner-only, pola SECURITY DEFINER yang ada)

- `simpan_varian_bean(p_id, p_nama, p_jenis, p_aktif)` — buat atau ubah; nama ganda → pesan jelas.
- `atur_menu_bean(p_produk_id, p_baris jsonb)` — ganti seluruh daftar bean satu menu sekaligus
  (`[{varian_id, gram}]`); tolak produk tanpa slot bean, varian ganda, gram ≤ 0.
- `ubah_lot_bean(p_lot_id, p_nama, p_varian_id, p_roaster, p_proses, p_tgl_roast,
  p_harga_per_gram, p_aktif)` — harga berbeda dari harga berlaku → baris `bahan_harga` baru
  berlaku hari ini (harga lama tetap untuk tanggal lalu). Stok tidak diubah di sini (pakai opname).
- `catat_pembelian_bean` dan `catat_stok_awal_bean` menerima `p_varian_id` (wajib) menggantikan
  `p_kelompok`.

### 4.4 UI

- **Katalog → Bahan**: daftar lot menampilkan varian dan jenis; tiap lot punya tautan **Ubah**
  ke form ubah lot. Form pembelian dan stok awal memilih varian dari daftar (plus tautan
  "kelola varian").
- **Varian bean** (halaman baru di Katalog → Bahan): daftar varian, tambah, ubah nama/jenis,
  aktif/nonaktif.
- **Katalog → Produk → menu kopi**: bagian "Bean yang dipakai" — daftar varian + takaran,
  tambah (pilih varian, isi gram), ubah gram, hapus; satu tombol simpan. Pilihan varian
  dikelompokkan per jenis (Espresso / Filter / Lainnya) — keputusan Claude: menu tidak punya
  kolom jenis, dan menambahkannya di luar cakupan.
- **Kasir**: tidak berubah tampilannya; isinya mengikuti `v_harga_produk` yang baru.
- Semua pengelolaan hanya untuk owner.

## 5. Kendala

- Urutan kerja DB → backend → UI → jahit; tidak ada dependency baru.
- Ledger tetap hanya ditulis RPC SECURITY DEFINER; revoke dari public dan anon, grant authenticated.
- Errcode baru mulai P0026.
- Production adalah satu-satunya database (tanpa Docker): migrasi dibuktikan lewat dry-run dalam
  transaksi yang dibatalkan, lalu diterapkan atas izin Arya.
- Aplikasi baru belum dipakai berjualan (0 transaksi), jadi perubahan `buat_transaksi` tidak
  menyentuh data penjualan.

## 6. Yang diserahkan ke pembangun

- Nama kolom/constraint, struktur file service/domain, bentuk komponen UI.
- Cara `v_harga_produk` dan `hitung_hpp` di-refactor, selama aturan §4.2 berlaku.
- Apakah laporan untung per lot menampilkan varian di samping/menggantikan kelompok.

## 7. Verifikasi

- pgTAP baru untuk tiap RPC dan untuk `v_harga_produk`/`buat_transaksi` (kombinasi tidak terdaftar
  tidak tampil dan ditolak; takaran per menu dipakai di HPP dan potongan stok).
- Dry-run production: skenario di atas, lalu bukti production tidak berubah.
- Vitest untuk parser form dan service; `npm run cek`, `npm test`, `npm run build`.
- Setelah terapan: Kasir tanpa menu kopi sampai daftar diisi; setelah Bajawa 18 g dipasang ke
  Black dan White, hanya dua kartu itu yang muncul.
