# Status pemeriksaan migration Supabase

## Status final: verifikasi schema dan history selesai

Update setelah uji integrasi: migration ke-20 `20261012061208_perbaiki_tipe_gelas_untung_per_lot.sql` sudah diterapkan pengguna. Checksum isi RPC remote cocok dengan repo; grant/search_path tetap sesuai. History version baru ditandai applied. Rincian bug dan hasil test ada pada `docs/uji-integrasi-pos-2026-10-12.md`.

- Diff `public,privat` menggunakan database shadow dari seluruh 19 migration menemukan tambahan objek aplikasi vanilla lama saja. Tidak ada perubahan schema baru yang ditemukan oleh engine pg-delta. Output diff tidak diterapkan ke database mana pun.
- Remote memiliki 14 kategori kas; `belanja_bahan` bertipe `persediaan` sesuai migration.
- 273 test pgTAP dalam 20 file lulus pada database audit lokal terpisah. Database lokal utama memiliki data seed/manual yang bertabrakan dengan fixture test, sehingga tidak di-reset. Database audit dibuat dari schema lokal dan kategori kas referensi tanpa data operasional. Ini bukan pengujian transaksi pada remote.
- `migration repair --status applied` berhasil mencatat seluruh 19 version September/Oktober yang sudah dijalankan manual. Tidak menjalankan ulang isi SQL. Lima version April dipertahankan.
- Pemeriksaan ulang history menunjukkan seluruh 19 version lokal cocok dengan remote. History remote-only April tetap perlu direkonsiliasi sebelum memakai `db push` pada perubahan mendatang; jangan menandainya reverted atau menghapusnya tanpa memulihkan sumber migration lama.

Batas verifikasi: diff schema tidak memeriksa data bisnis, login, atau alur browser. Berikutnya pasang tipe Database pada client, pastikan master/akun owner/wadah kas sesuai, dan uji aplikasi baru sebelum cutover. Database audit sementara lokal: `codex_pos_audit_20261012` (percobaan salinan awal tidak lengkap) dan `codex_pos_audit_clean_20261012` (suite lulus).

## Riwayat: setelah pengguna menjalankan 19 SQL, sebelum repair history

Pemeriksaan ulang pada project `rnohilsczuqdcsquhpmp` menemukan seluruh 14 tabel baru; RLS aktif pada semuanya. Delapan RPC yang diperiksa sudah ada: `buat_transaksi`, `batalkan_transaksi`, `simpan_bahan_non_bean`, `simpan_resep_baru`, `saldo_kas`, `laporan_laba_rugi`, `laporan_arus_kas`, dan `untung_per_lot`.

Namun history `supabase_migrations.schema_migrations` tetap hanya mencatat 5 migration April; 19 version lokal belum tercatat. Ini konsisten dengan menjalankan SQL manual di SQL Editor. **Jangan menjalankan ulang 19 migration hanya karena CLI menganggapnya pending.** Objek inti sudah ada. Selanjutnya bandingkan schema/kontrak, grant, dan policy lengkap dengan repo sebelum menyelaraskan history sebagai applied. Keberadaan tabel/RPC dan RLS belum membuktikan seluruh isi 19 file identik atau semua policy/grant benar.

Pemeriksaan ini hanya SELECT; tidak mengubah history atau data. Uji integrasi dan pengisian master/akun owner tetap diperlukan sebelum berjualan dengan aplikasi baru.

## Riwayat: hasil setelah login, sebelum SQL dijalankan

Target: `rnohilsczuqdcsquhpmp`. **Seluruh 19 migration schema baru dalam tabel di bawah belum tercatat sebagai diterapkan di remote.** `migration list --project-ref` berhasil setelah login.

Riwayat remote hanya berisi 5 version lama: `20260419073452`, `20260419073453`, `20260420052515`, `20260420055053`, dan `20260420150103`. Kelimanya tidak ada dalam folder migration schema baru lokal. Jangan menghapus atau menandai history itu hanya untuk memaksa push; perlu rekonsiliasi jalur migration lama dan baru.

SELECT read-only pada katalog remote juga tidak menemukan satu pun dari tabel/view dan RPC inti yang diperiksa: `pengguna`, `shift`, `bahan`, `bahan_harga`, `produk`, `resep_versi`, `resep_baris`, `stok_gerakan`, `kas_wadah`, `kas_kategori`, `kas_gerakan`, `transaksi`, `transaksi_item`, `tutup_kasir`, `v_harga_produk`, `v_stok_bahan`, `v_stok_menipis`, `buat_transaksi`, `batalkan_transaksi`, `simpan_bahan_non_bean`, `simpan_resep_baru`, `saldo_kas`, `laporan_laba_rugi`, `laporan_arus_kas`, dan `untung_per_lot`.

Ini menguatkan bahwa schema baru belum diterapkan ke project ini, bukan sekadar history yang lupa ditulis. Pemeriksaan ini tidak membandingkan semua objek SQL satu per satu. Tidak ada migration atau perubahan data yang dilakukan.

Sebelum menerapkan: jalankan test database lokal dan tinjau dampak migration hak akses terhadap aplikasi lama yang masih berjualan, lalu siapkan penerapan terurut dan penanganan perbedaan history. Perbaikan frontend sesi ini tidak membutuhkan migration tambahan, tetapi aplikasi SvelteKit memerlukan schema baru tersebut.

## Catatan percobaan awal sebelum login

Pemeriksaan read-only menggunakan CLI 2.117.0 berhenti dengan `LegacyPlatformAuthRequiredError`: tidak ada access token Supabase pada sesi ini. Tidak ada browser/dashboard yang tersedia untuk pemeriksaan alternatif. Tidak ada migration yang dijalankan.

Untuk melanjutkan, login melalui terminal sendiri (jangan mengirim access token atau password ke chat):

```bash
npx supabase@2.117.0 login
```

Setelah login, beri tahu agent untuk melanjutkan pemeriksaan. CLI yang tersedia mendukung:

```bash
npx supabase@2.117.0 migration list --project-ref rnohilsczuqdcsquhpmp
```

Jika meminta password database dan tidak ingin memakai CLI, buka SQL Editor project tujuan dan jalankan query read-only berikut, lalu bagikan hasilnya:

```sql
select version, name
from supabase_migrations.schema_migrations
order by version;
```

Jika tabel history tidak ada/kosong, atau SQL pernah dijalankan manual melalui SQL Editor, history saja belum membuktikan schema belum diterapkan. Perlu memeriksa tabel, fungsi, policy, dan grant yang dibuat masing-masing migration sebelum menerapkannya ulang. Menjalankan ulang file CREATE yang sudah ada dapat gagal.

Daftar lokal yang akan dicocokkan:

| Version | Migration |
|---|---|
| 20260910142454 | ekstensi_dan_schema_privat |
| 20260910143416 | pengguna_dan_shift |
| 20260910145310 | bahan_dan_harga |
| 20260910145942 | produk_dan_resep |
| 20260910150942 | stok_gerakan |
| 20260910152149 | kas |
| 20260910152824 | transaksi |
| 20260911135232 | harga_produk |
| 20260911141313 | rpc_buat_transaksi |
| 20260912033336 | rpc_pembelian_bean |
| 20260912035600 | rpc_stok_manual |
| 20260912145147 | rpc_kas |
| 20260912152525 | rpc_batalkan_transaksi |
| 20260912154519 | kunci_hak_akses |
| 20261001125757 | saldo_kas_rpc |
| 20261001130753 | tutup_kasir_timezone |
| 20261003013645 | ambang_stok |
| 20261003015515 | laporan |
| 20261003031322 | kelola_bahan_non_bean |

Migration vanilla lama di folder `migrations/` adalah jalur terpisah, bukan bagian dari 19 file schema baru ini.
