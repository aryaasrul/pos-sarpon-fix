# Stok awal bean, stok awal buku, dan wadah kas — design

Tanggal: 2026-12-16 · Status: draft, menunggu persetujuan Arya
Melengkapi: `2026-09-08-rombak-pos-sveltekit-design.md` §9 langkah 3–4 dan
`docs/runbook-peralihan.md` langkah 4.

## 1. Kenapa

Saat peralihan, owner harus memasukkan apa yang **sudah ada** di toko: lot bean di rak, stok
buku, dan uang di tiap wadah kas. Spec induk sudah merencanakannya (`stok_gerakan` jenis
`awal`, `kas_gerakan` kategori `saldo_awal`) dan database sudah mendukung, tetapi aplikasi
belum punya jalurnya:

- lot bean hanya bisa dibuat lewat **Pembelian bean**, yang selalu mencatat uang keluar
  (`belanja_bahan`) — memakainya untuk stok lama membuat laporan seolah ada belanja hari itu
  dan saldo kas minus;
- tidak ada form membuat **wadah kas**, padahal saldo awal, pembelian, dan kasir butuh wadah;
- stok buku bisa diisi lewat opname, tetapi satu per satu (48 judul) dan tercatat sebagai
  "opname", bukan stok awal.

Ditemukan saat Arya mencoba memasukkan bean di preview (2026-12-16).

## 2. Tujuan · non-tujuan · anti-tujuan

Tujuan:
- G1. Owner bisa membuat lot bean lama beserta gram hasil timbang dan harga per gram,
  **tanpa** gerakan kas.
- G2. Owner bisa mengisi stok awal semua buku **sekaligus dari satu tabel**, tanpa gerakan kas.
- G3. Owner bisa membuat wadah kas (nama, jenis) beserta saldo awalnya dalam satu langkah.

Non-tujuan: mengubah Pembelian bean/buku yang sudah ada; edit/hapus wadah; impor CSV;
stok awal untuk bahan non-bean (tidak dilacak stoknya).

Anti-tujuan (gagal walau "jalan"):
- stok awal tercatat sebagai belanja, pendapatan, atau susut di laporan;
- stok awal bisa dipakai berulang untuk menutupi selisih stok buku (itu tugas opname);
- kasir (bukan owner) bisa memakai salah satu jalur ini.

## 3. Pendekatan

Dipertimbangkan:
1. **Tiga fungsi database baru, satu per tugas** — sama dengan pola yang ada (ledger hanya
   ditulis RPC SECURITY DEFINER yang memeriksa owner), tiap fungsi diuji terpisah, fungsi
   pembelian tidak tersentuh. **Dipilih Arya.**
2. Opsi "tanpa kas" di fungsi pembelian — fungsi lebih sedikit, tetapi pembelian bercabang dua
   arti dan bisa tercatat tanpa uang keluar karena satu centang; fungsi yang sudah teruji berubah.
3. Insert langsung dari server — dicoret: membuka kunci tabel ledger yang sengaja ditutup.

## 4. Desain

### 4.1 Database (3 migration)

**`catat_stok_awal_bean(p_nama, p_roaster, p_proses, p_tgl_roast, p_kelompok, p_gram,
p_harga_per_gram) returns bigint`** — SECURITY DEFINER, `search_path = public, privat, pg_temp`.
- Owner saja (`privat.peran_saya() is distinct from 'owner'` → 42501).
- `p_gram > 0`; `p_harga_per_gram > 0` (keputusan Claude: harga 0 diam-diam membuat HPP
  kopi terlalu murah; lot gratis bisa diisi harga nyata pasarnya).
- Insert `bahan` (jenis `bean`, satuan `gram`, `lacak_stok = true`, kolom lot sama seperti
  `catat_pembelian_bean`, `tgl_terima = current_date`), `bahan_harga` (harga per gram,
  `berlaku_dari = current_date`, catatan "Stok awal"), `stok_gerakan` jenis `awal`
  sebesar `p_gram`. **Tidak** menulis `kas_gerakan`.
- Mengembalikan id lot. Grant execute hanya ke `authenticated`.

**`catat_stok_awal_buku(p_baris jsonb) returns integer`** — SECURITY DEFINER, owner saja.
- `p_baris` = array `[{ "bahan_id": <id buku>, "jumlah": <bilangan bulat > 0> }, ...]`,
  minimal satu baris; `bahan_id` tidak boleh ganda dalam satu panggilan.
- Setiap `bahan_id` harus buku: ada di `v_buku` (bahan `barang` + produk kategori `buku`).
- Setiap buku **belum pernah punya baris `stok_gerakan` apa pun**; kalau ada, seluruh
  panggilan ditolak dengan pesan yang menyebut judulnya ("… sudah punya riwayat stok, pakai
  opname").
- Semua-atau-tidak-sama-sekali: satu baris salah → tidak ada yang tersimpan.
- Insert satu `stok_gerakan` jenis `awal` per baris; mengembalikan jumlah baris tersimpan.
- Buku dengan stok fisik 0 tidak dikirim (tidak perlu baris).

**`buat_wadah_kas(p_nama, p_jenis, p_saldo_awal) returns bigint`** — SECURITY DEFINER,
owner saja.
- `p_jenis in ('tunai','bank','ewallet')`, nama unik (constraint yang ada; pesan
  23505 diterjemahkan "Nama wadah sudah dipakai"), `p_saldo_awal >= 0`.
- Insert `kas_wadah`; bila `p_saldo_awal > 0` insert `kas_gerakan` kategori `saldo_awal`
  bernilai positif (`shift_id = privat.shift_terbuka()`, catatan "Saldo awal"). Satu transaksi.

Tidak ada tabel, kolom, atau constraint baru. `stok_gerakan.jenis = 'awal'` dan kategori
`saldo_awal` sudah ada sejak tahap 0b.

### 4.2 Backend (SvelteKit)

- `src/lib/services/stok-awal.ts`: `catatStokAwalBean`, `catatStokAwalBuku`,
  `daftarBukuStokAwal` (buku + apakah sudah punya riwayat stok).
- `src/lib/services/kas.ts`: `buatWadahKas`.
- `src/lib/domain/stok-awal.ts`: pembaca form murni (validasi angka, baris buku, baris kosong
  dibuang) — diuji Vitest.
- `src/lib/server/supabase.ts`: tambah `NullableArgs` untuk parameter lot yang boleh null.
- `src/lib/types/db.ts`: tambah tanda tangan tiga fungsi.

### 4.3 UI

- **Katalog → Bahan**: form kedua "Stok awal lot bean (tanpa kas)" di samping
  "Pembelian bean baru": nama, roaster, proses, tanggal roast, kelompok, gram hasil timbang,
  harga per gram. Teks bantu: "Untuk bean yang sudah ada saat peralihan. Bean yang baru dibeli
  pakai Pembelian."
- **Katalog → Buku → Stok awal** (halaman baru `/katalog/buku/stok-awal`, tautan dari tab Buku):
  tabel semua buku aktif — judul, penulis, kotak jumlah. Buku yang sudah punya riwayat stok
  tampil terkunci dengan stok sekarang. Satu tombol "Simpan stok awal". Kotak kosong/0 dilewati.
- **Kas**: bagian "Wadah kas" — daftar wadah + saldo, form tambah: nama, jenis, saldo awal.
- Semua hanya untuk owner (halaman/aksi menolak kasir, sama seperti pembelian).

## 5. Verifikasi

- pgTAP (repo, `supabase/tests/22–24_*.sql`): hak akses (anon/kasir/tanpa identitas ditolak),
  efek tulis (lot + harga + stok `awal`, tanpa kas; stok buku; wadah + saldo), penolakan
  (gram/harga tidak valid, bukan buku, buku sudah punya riwayat, id ganda, jenis wadah salah,
  nama ganda), dan semua-atau-tidak.
- Docker lokal tidak tersedia, jadi pgTAP **dijalankan di production di dalam satu transaksi yang
  dibatalkan** (pola dry-run arsip), lalu dibuktikan production tidak berubah.
- Vitest untuk domain & service; `npm run cek`, `npm test`, `npm run build`.
- Setelah migration diterapkan dan deploy preview: coba ketiga form di preview dengan data
  nyata hanya atas persetujuan Arya (ini menulis ke production).

## 6. Penerapan ke production

- Claude menerapkan ketiga migration ke production lewat connector (disetujui Arya
  2026-12-16), setelah dry-run hijau, lalu mencatatnya di riwayat migration dengan versi yang
  sama dengan nama file.
- Migration arsip `20261216093000` tetap belum diterapkan (tetap langkah hari peralihan).
- Runbook langkah 4 diperbarui: bean → "Stok awal lot bean", buku → "Stok awal buku",
  wadah → "Kas → Wadah kas".

## 7. Risiko

- Migration baru diterapkan **sebelum** migration arsip yang bertimestamp lebih awal — riwayat
  migration jadi tidak berurutan; ditangani `migration repair` yang sudah ada di runbook.
- Stok awal bean tidak dibatasi "sekali": setiap panggilan membuat lot baru, sama dengan
  pembelian. Penyalahgunaan (bean baru dicatat tanpa kas) hanya bisa oleh owner; diterima.
- Preview memakai database production: mencoba form = menulis data nyata.

## 8. Diserahkan ke pembangun

Tata letak detail form dan teks bantu mengikuti tema brutal yang ada; urutan kolom tabel buku;
nama berkas pgTAP.
