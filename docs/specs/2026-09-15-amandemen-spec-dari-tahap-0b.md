# Amandemen spec — temuan dari eksekusi tahap 0b

**Tanggal:** 2026-09-15
**Terhadap:** [`2026-09-08-rombak-pos-sveltekit-design.md`](2026-09-08-rombak-pos-sveltekit-design.md)
**Status:** catatan temuan, belum ada keputusan. Bagian 3 menunggu penilaian pemilik.

Tahap 0b dieksekusi penuh — 16 task, 14 tabel, 3 view, 16 function, 237 test pgTAP hijau di
stack lokal, nol migration ke remote. Selama eksekusi ditemukan **15 cacat pada plan dan
spec**, dua **bug Critical** yang lolos sampai review akhir, dan beberapa hal yang membuat
kalimat di spec tidak lagi benar.

Dokumen ini mencatat semuanya. Spec induk sengaja **tidak** diedit di tempat, supaya jejak
"apa yang dulu dikira benar" tidak hilang — tapi siapa pun yang membaca spec induk harus
membaca dokumen ini juga.

---

## 1. Spec sekarang salah — wajib dikoreksi sebelum dipakai lagi

### 1.1 Skala uang: `numeric(12,2)` → `numeric(14,2)`

Spec menulis `numeric(12,2)` di empat tempat, padahal Global Constraint plan berbunyi
"Semua uang: `numeric(14,2)`":

| Spec baris | Kolom |
|---|---|
| 143 | `produk.harga_tetap` |
| 146 | `produk.biaya_lain` |
| 368 | `transaksi_item.harga_satuan` |
| 369 | `transaksi_item.hpp_satuan` |

**Yang dibangun: `numeric(14,2)`.** Aturan "semua uang" bersifat universal dan ditujukan ke
implementer; empat kolom dengan skala berbeda membuat aturan itu tak bermakna. Risiko overflow
nol di kedua pilihan — `numeric(12,2)` saja sudah sampai 10 miliar rupiah. Ini murni soal
konsistensi.

`resep_baris.jumlah` **tetap** `numeric(12,3)`: itu takaran resep, bukan kuantitas stok.

### 1.2 `revoke execute ... from PUBLIC` tidak mencabut `anon` di Supabase

Spec §6 menutup dengan: *"`EXECUTE` untuk setiap function baru dicabut dari `PUBLIC` lalu
diberikan eksplisit."*

**Aturan itu tidak cukup, dan selama 6 task pertama kami mengira sudah aman.** Supabase memberi
`EXECUTE` ke `anon`, `authenticated`, dan `service_role` **masing-masing** lewat
`ALTER DEFAULT PRIVILEGES` — bukan lewat pseudo-role `PUBLIC`. Jadi mencabut dari `PUBLIC`
mencabut sesuatu yang memang tidak pernah diberikan.

Dibuktikan langsung: `set role anon; select public.nomor_transaksi();` **berhasil**, padahal
revoke-nya sudah terpasang.

**Aturan pengganti — setiap function baru butuh tiga statement:**

```sql
revoke execute on function public.<fn>(<args>) from public;
revoke execute on function public.<fn>(<args>) from anon;
grant  execute on function public.<fn>(<args>) to authenticated;
```

Trigger function dapat revoke tapi **tanpa** grant — dia dipanggil mekanisme trigger di bawah
owner tabel, tidak pernah oleh role mana pun.

Dijaga permanen oleh `supabase/tests/13_hak_akses.sql`: sapuan katalog atas `pg_proc`, bukan
daftar nama, jadi function yang dibuat besok ikut tercakup otomatis.

### 1.3 Cara menguji revoke `anon` — jangan panggil function-nya sebagai `anon`

Pola yang tampak benar tapi **kosong makna**:

```sql
-- SALAH: lolos baik revoke-nya ada maupun tidak
select throws_ok($$ select public.buat_transaksi(...) $$, '42501', null, '...');
```

Sebabnya: pemeriksaan auth di dalam body juga melempar `42501`. Kalau `anon` masih punya
EXECUTE, body-nya tetap jalan dan tetap melempar kode yang sama. Test-nya hijau dalam dua
keadaan yang berlawanan.

**Yang benar — tanya katalognya:**

```sql
select ok(
  not has_function_privilege('anon', 'public.<fn>(<args>)', 'execute'),
  'anon tidak punya EXECUTE di <fn>'
);
```

### 1.4 Guard peran wajib null-safe

`privat.peran_saya()` mengembalikan **NULL** untuk pemanggil tanpa baris `pengguna` aktif. Di
SQL, `NULL <> 'owner'` bernilai NULL — bukan true — sehingga `if ... then raise` **tidak pernah
menyala** dan pemanggil tak dikenal melewati penjaga owner-only begitu saja.

Pakai `is distinct from` untuk setiap perbandingan peran yang dibalik, atau jaga dengan
`is null`.

**Dan uji dengan pemanggil yang benar-benar tak dikenal** — `set_config('request.jwt.claims',
'{"role":"authenticated"}', true)` tanpa key `sub`, sehingga `auth.uid()` NULL. Test memakai
role kasir **tidak** menutupi kasus ini: untuk nilai non-null, `<>` dan `is distinct from`
berperilaku identik.

### 1.5 Hak `authenticated` di tabel ledger: hanya `SELECT`

Spec §6 tabel akses menulis kasir boleh *"tulis `opname`/`waste`/`sample`"* langsung ke
`stok_gerakan`.

**Yang dibangun: tidak boleh.** `authenticated` hanya pegang `SELECT` di `stok_gerakan`,
`kas_gerakan`, `transaksi`, `transaksi_item`, `tutup_kasir`. Seluruh penulisan lewat RPC
`SECURITY DEFINER`.

Alasannya konkret, bukan purisme:

- `grant insert on stok_gerakan` memungkinkan kasir menulis baris `jenis='opname'` langsung,
  **melewati validasi `jumlah_fisik`** yang justru ditambahkan untuk menolak hitungan negatif.
- `grant update on transaksi` + policy `transaksi_batal` memungkinkan owner menandai transaksi
  batal — memenuhi check `batal_lengkap` — **tanpa satu pun baris pembalik ditulis**, persis
  invariant yang `batalkan_transaksi()` ada untuk menjaganya.

Policy-policy itu **tetap didefinisikan** tapi jadi tak terjangkau. Konsekuensinya: RLS bukan
lagi deskripsi lengkap siapa boleh apa — harus dibaca bersama tabel grant. Jangan kembalikan
grant-nya demi "menghidupkan policy mati" tanpa menimbang ulang apakah penulisan langsung itu
memang perlu.

Dijaga oleh test yang memaku `authenticated` ke persis `SELECT` di kelima tabel itu.

### 1.6 `v_saldo_kas` tidak boleh dibaca `authenticated` — dan ini mengubah plan Tahap 3

Global Constraint mewajibkan setiap view `security_invoker = true`. Akibatnya `sum()` di
`v_saldo_kas` jalan di bawah policy pembacanya — dan untuk kasir, policy `kas_gerakan_baca`
membatasi ke shift-nya sendiri.

**View-nya tetap mengembalikan baris, dengan angka yang salah.** Dibuktikan: saldo sebenarnya
Rp 1.000.000, kasir melihat **0**.

View yang menjawab pertanyaan uang dengan angka karangan lebih berbahaya daripada yang menolak.
`SELECT` dicabut dari `authenticated`. `tutup_kasir_harian()` tidak terpengaruh — dia
`SECURITY DEFINER`, jalan sebagai `postgres`, dan terbukti tetap membaca saldo penuh.

> **Dampak langsung:** `docs/plans/2026-09-08-tahap-3-kas.md:79` memanggil
> `db.from('v_saldo_kas')` dari server SvelteKit, yang jalan sebagai `authenticated`.
> **Plan itu akan gagal di hari pertama.** Tahap 3 butuh RPC `SECURITY DEFINER` untuk saldo,
> seperti setiap jawaban uang lain di sistem ini.

### 1.7 Default privileges dicabut — tabel baru lahir tanpa akses `anon`

`pg_default_acl` semula memberi `anon` hak penuh atas objek yang **belum dibuat**. Penguncian
tahap 0b hanya menyapu daftar nama, jadi tabel ke-15 akan mewarisi lubangnya lagi.

Sekarang ditambahkan:

```sql
alter default privileges in schema public revoke all on tables    from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke all on functions from anon;
```

**Untuk catatan cutover:** ini hanya berlaku untuk objek yang **baru dibuat**. Tidak ada tabel
aplikasi lama yang tersentuh. Tapi setiap tabel **baru** yang ditambahkan tim aplikasi lama
sebelum cutover akan lahir tanpa akses `anon` dan **403 lewat PostgREST**. Itu postur yang
memang diinginkan, tapi harus diketahui.

### 1.8 Kolom `bahan_bean_id` di `buat_transaksi` wajib divalidasi

Spec §5 mendefinisikan `buat_transaksi(p_items jsonb, ...)` dengan catatan harga dan HPP tidak
diterima dari client. **Benar soal rumusnya, dan tidak cukup.**

`bahan_bean_id` — satu input yang paling mengayun HPP — datang dari payload yang sama dan
semula tidak divalidasi sama sekali. Dibuktikan: kasir mengirim id bahan `'Air'` (non-bean,
nonaktif, Rp 1/ml) untuk produk berslot bean, penjualan **berhasil seharga Rp 2.000 alih-alih
Rp 5.000**, dan 15 gram air terpotong dari stok.

Sekarang RPC menerima **persis apa yang ditawarkan papan menu** — `jenis = 'bean'`, `aktif`,
dan stok > 0 — ditolak dengan `P0016`/`P0018`.

### 1.9 `buat_transaksi` wajib menolak pengguna nonaktif

`pengguna` sengaja tidak punya hak DELETE — orang tidak dihapus, hanya dinonaktifkan. Artinya
**`aktif = false` adalah mekanisme pemberhentian**.

`buat_transaksi()` semula hanya mengecek ada-tidaknya JWT, bukan lewat `privat.peran_saya()`
seperti tujuh RPC lainnya. Dibuktikan: kasir dengan `aktif = false` tetap mendapat nomor
transaksi lengkap dengan potongan stok dan catatan kas.

Sekarang dijaga `privat.peran_saya() is null`.

---

## 2. Syarat spec yang belum dikerjakan

### 2.1 pgTAP wajib #5 — paritas harga dengan sistem lama

Spec §8 mewajibkan lima test pgTAP di tahap 0b. **Empat terpenuhi. Yang kelima tidak, karena
plan tahap 0b tidak pernah menjadikannya task.**

> *"Harga hasil `v_harga_produk` sama dengan harga sistem lama. Diuji lewat tabel fixture
> berisi pasangan (menu, bean, takaran, `fixed_cost`, margin, pembulatan → harga yang
> dihasilkan sistem sekarang), diambil dari **7 menu produksi** sebelum cutover."*

`supabase/tests/07_harga_produk.sql` yang ada memakai angka contoh dari spec §4.4 — bukan menu
produksi nyata. Jadi rumus harganya terbukti konsisten dengan dirinya sendiri, tapi **belum
pernah dibuktikan menghasilkan angka yang sama dengan yang dibayar pelanggan hari ini**.

Ini pemeriksaan paling penting sebelum cutover: kalau harga bergeser diam-diam, yang memberi
tahu adalah pelanggan.

**Butuh dari pemilik:** 7 menu produksi beserta bean, takaran, biaya tetap, margin, pembulatan,
dan **harga yang dikeluarkan sistem lama**. Setelah itu test-nya kecil.

---

## 3. Butuh keputusan pemilik

### 3.1 Tutup kasir lewat tengah malam saat ini ditolak

Database jalan di **UTC**, toko di **WIB (UTC+7)**. Penjaga `P0017` yang baru membandingkan
`p_tanggal` dari client dengan `current_date` server — jadi tutup kasir antara **00:00–07:00
WIB** membawa tanggal client satu hari di depan tanggal server dan **ditolak mentah-mentah**.

Warung kopi tutup buku lewat tengah malam itu biasa.

Pilihan:

1. Pin session/RPC ke `Asia/Jakarta`
2. Ambil tanggalnya dari server, jangan terima dari client
3. **Hapus parameternya.** Kalau `p_tanggal` wajib sama dengan hari ini, kenapa dia ada? Ini
   mengubah signature RPC yang sudah dipublikasikan — keputusan level spec.

### 3.2 Daftar 14 kategori kas

Ditanam sebagai seed. Perlu mata pemilik: ada biaya rutin yang belum masuk? (sampah, keamanan,
maintenance mesin, kemasan/cup, marketing, pajak, langganan software). Menambah kategori =
satu baris `insert`, bukan ubah schema — tapi lebih enak ketahuan sebelum Tahap 3 dan 4
dibangun di atasnya.

### 3.3 `catat_pembelian_bean` tidak punya idempotency key

Beda dengan `buat_transaksi` yang punya `client_request_id`. Tombol "catat pembelian" ter-klik
dua kali = **dua lot terpisah**. Signature-nya dikunci spec §5, jadi menambah parameter adalah
keputusan level spec.

---

## 4. Dampak ke plan Tahap 1–4

Plan Tahap 2, 3, dan 4 ditulis **sebelum** tahap 0b dieksekusi. Karena 0b menemukan 15 cacat
dan mengubah beberapa kontrak, plan-plan itu **perlu disegarkan dulu terhadap schema yang
benar-benar jadi**, bukan langsung dieksekusi.

Yang sudah pasti basi:

- **Tahap 3** memanggil `v_saldo_kas` langsung dari server (§1.6) — akan gagal.
- Errcode `P0016`, `P0017`, `P0018` sekarang terpakai; penomoran baru mulai `P0019`.
- Setiap RPC menolak pemanggil nonaktif dan memvalidasi argumennya lebih ketat daripada saat
  plan itu ditulis — pesan error di UI harus menyesuaikan.

---

## 5. Yang tidak berubah

Tiga masalah asal tetap jadi ukuran keberhasilan, dan ketiganya sudah dijawab di lapisan
database:

- **Potong stok ganda** — mati secara struktural. `stok_gerakan` jenis `'jual'` ditulis di satu
  tempat saja, dan `tests/14_tanpa_trigger.sql` menjaga **seluruh schema** (bukan cuma empat
  tabel): satu-satunya trigger non-internal yang boleh ada adalah dua penolak append-only.
- **Resep di luar sistem** — `resep_versi`/`resep_baris` berversi tanggal; HPP dan harga jual
  dihitung di SQL dan hanya di SQL.
- **Tidak ada visibilitas keuangan** — ledger kas append-only, `tipe_akun` memisahkan yang
  masuk perhitungan laba dari yang tidak.

Model ledger, aturan append-only, larangan trigger, dan "harga hanya dihitung di SQL" semuanya
bertahan tanpa perubahan.
