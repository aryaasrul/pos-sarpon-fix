# Spec: Rombak POS Toko Terang ke SvelteKit + model ledger

**Tanggal:** 2026-09-08
**Status:** disetujui untuk masuk tahap perencanaan implementasi
**Audit pendahulu:** [`docs/audit-schema-produksi.md`](../audit-schema-produksi.md)

> ⚠️ **Baca amandemen dulu:** [`2026-09-15-amandemen-spec-dari-tahap-0b.md`](2026-09-15-amandemen-spec-dari-tahap-0b.md)
>
> Eksekusi tahap 0b menemukan 15 cacat pada plan dan spec ini, termasuk dua bug Critical.
> Beberapa hal di dokumen ini **sekarang salah** — terutama skala uang di §4.3 dan §4.8, aturan
> `revoke ... from PUBLIC` di §6, dan hak tulis kasir di tabel ledger pada tabel akses §6.
> Dokumen ini sengaja tidak diedit di tempat supaya jejak "apa yang dulu dikira benar" tidak
> hilang. Jangan pakai spec ini tanpa membaca amandemennya.

---

## 1. Tujuan

Membangun ulang POS warung kopi specialty dengan tiga sasaran, semuanya berakar pada
masalah model data, bukan tampilan:

1. **Stok bean bisa dipercaya** — tahu sisa gram sebenarnya, dan kalau melenceng tahu
   melencengnya dari mana.
2. **Resep tidak lagi disimpan manual di luar sistem** — takaran dan komposisi non-bean
   masuk sistem, berversi, dan menurunkan harga jual secara otomatis.
3. **Uang bisa menjawab pertanyaan pemilik** — untung bersih sebenarnya, uang ada di mana,
   modal sudah balik berapa, dan laci cocok atau tidak.

Sekaligus memindahkan fondasi dari SPA vanilla JS ke SvelteKit.

## 2. Latar

Sistem berjalan sejak 2025-08-03: 464 transaksi, 1.391 baris item, 853 pengeluaran,
35 ingredient, 7 menu. Audit schema produksi menemukan tiga hal yang membentuk spec ini:

- **Stok dipotong dua kali setiap penjualan.** Trigger `trg_stock_decrement_on_sale` yang
  tidak tercatat di migration mana pun berjalan bersamaan dengan pengurangan stok di dalam
  RPC `create_transaction`. 13 dari 35 ingredient bernilai negatif. Diputuskan **tidak
  di-hotfix**; dibereskan lewat timbang fisik saat cutover.
- **`migrations/000_init_schema.sql` adalah rekonstruksi, bukan rekaman.** 19 selisih
  struktur terhadap produksi. Satu regresi (`js/input-manual.js:54`) lahir justru karena
  mempercayai file itu.
- **Harga jual sudah diturunkan dari harga bean** (`js/utils.js:109`), tapi
  `ingredients.purchase_price` adalah satu angka yang ditimpa — sehingga harga historis
  tidak bisa direkonstruksi.

## 3. Keputusan

| # | Keputusan | Alasan |
|---|---|---|
| D1 | SvelteKit + `adapter-vercel`, akses lewat browser/PWA | Logika harga & HPP bisa dijalankan di server; Capacitor/Android dipensiunkan |
| D2 | Data lama diarsip; master data dipindah, transaksi mulai bersih dari cutover | Angka stok lama sudah rusak, tidak ada yang layak dipulihkan |
| D3 | **Satu lot bean = satu baris `bahan`**, harganya permanen | Jawaban pemilik: "lot baru = bean baru". Menghapus kebutuhan FIFO/rata-rata bergerak sepenuhnya |
| D4 | Stok dan uang disimpan sebagai **ledger**, bukan saldo | Bug potong-dobel jadi mustahil secara struktural; angka selalu tertelusur |
| D5 | Bahan non-bean dilacak **harganya saja**, bukan stoknya | Angka stok yang telat diinput lebih berbahaya daripada tidak ada angka |
| D6 | Buku = produk dengan resep satu baris (dirinya sendiri, qty 1) | Menghapus percabangan `IF item_type='book'` yang melahirkan bug |
| D7 | Resep **berversi**, bukan delete-then-insert | Menjawab "resep yang kusimpan manual" |
| D8 | Wadah kas menggantikan kolom `payment_method` | QRIS selama ini tercatat sebagai cash karena metode dan tujuan uang adalah dua langkah terpisah |
| D9 | Belanja bahan bertipe akun **persediaan**, bukan beban | Bulan restock besar tidak lagi terlihat rugi palsu |
| D10 | Tabel `pengguna` + `shift` dibuat sejak awal, UI belum bercabang peran | "Sekarang sendiri, nanti ada karyawan" — nol biaya sekarang, tanpa migrasi nanti |
| D11 | Schema baru menumpang **project Supabase yang sama** | Pilihan pemilik. Dimitigasi dengan pengembangan wajib di stack lokal |
| D12 | Tailwind CSS | Pilihan pemilik. CSS lama tidak dipakai ulang; font Axiforma tetap |

## 4. Model data

14 tabel. Semua PK `bigint generated always as identity` kecuali `pengguna` (uuid, mengikuti
`auth.users`).

### 4.1 Orang

```sql
create table pengguna (
  id     uuid    primary key references auth.users(id) on delete restrict,
  nama   text    not null,
  peran  text    not null default 'kasir' check (peran in ('owner','kasir')),
  aktif  boolean not null default true
);

create table shift (
  id           bigint  generated always as identity primary key,
  dibuka_oleh  uuid    not null references pengguna(id),
  dibuka_pada  timestamptz not null default now(),
  kas_awal     numeric(14,2) not null default 0,
  ditutup_oleh uuid    references pengguna(id),
  ditutup_pada timestamptz,
  catatan      text
);

create unique index satu_shift_terbuka on shift ((true)) where ditutup_pada is null;
```

Peran **wajib** disimpan di sini, bukan di `auth.users.raw_user_meta_data` — metadata itu
bisa diubah sendiri oleh user lewat API auth, sehingga tidak aman untuk otorisasi.

### 4.2 Bahan

```sql
create table bahan (
  id          bigint  generated always as identity primary key,
  nama        text    not null,
  jenis       text    not null check (jenis in ('bean','non_bean','barang')),
  satuan      text    not null check (satuan in ('gram','ml','pcs')),
  lacak_stok  boolean not null default false,
  aktif       boolean not null default true,
  kelompok    text,                       -- pengikat antar-lot, mis. "Gayo Wine Natural"
  roaster     text,
  proses      text,
  tgl_roast   date,
  tgl_terima  date,
  catatan     text,
  dibuat_pada timestamptz not null default now(),

  constraint bean_wajib_gram check (jenis <> 'bean' or (satuan = 'gram' and lacak_stok))
);

create table bahan_harga (
  id           bigint  generated always as identity primary key,
  bahan_id     bigint  not null references bahan(id) on delete restrict,
  harga_satuan numeric(14,4) not null check (harga_satuan >= 0),
  berlaku_dari date    not null,
  catatan      text,
  dibuat_pada  timestamptz not null default now(),
  unique (bahan_id, berlaku_dari)
);
```

Bean: satu baris `bahan` per lot, tepat satu baris `bahan_harga` yang tidak pernah berubah.
Non-bean: satu baris `bahan`, `bahan_harga` bertambah setiap harga berubah.

Input selalu dalam bentuk yang manusiawi ("1 kg Rp 135.000"); pembagian ke harga per satuan
dilakukan sistem dan hasilnya yang disimpan.

```sql
create function harga_bahan(p_bahan_id bigint, p_tanggal date default current_date)
returns numeric language sql stable as $$
  select harga_satuan from bahan_harga
  where bahan_id = p_bahan_id and berlaku_dari <= p_tanggal
  order by berlaku_dari desc limit 1
$$;
```

### 4.3 Produk & resep

```sql
create table produk (
  id          bigint  generated always as identity primary key,
  nama        text    not null,
  kategori    text    not null,
  aktif       boolean not null default true,
  harga_mode  text    not null default 'turunan' check (harga_mode in ('turunan','tetap')),
  harga_tetap numeric(12,2),
  margin      numeric(5,4)  not null default 0.30 check (margin >= 0),
  pembulatan  integer       not null default 1000 check (pembulatan > 0),
  biaya_lain  numeric(12,2) not null default 0,
  dibuat_pada timestamptz   not null default now(),

  constraint harga_tetap_wajib check (harga_mode <> 'tetap' or harga_tetap is not null)
);

create table resep_versi (
  id           bigint  generated always as identity primary key,
  produk_id    bigint  not null references produk(id) on delete restrict,
  versi        integer not null,
  berlaku_dari date    not null,
  catatan      text,
  dibuat_oleh  uuid    references pengguna(id),
  dibuat_pada  timestamptz not null default now(),
  unique (produk_id, versi),
  unique (produk_id, berlaku_dari)
);

create table resep_baris (
  id             bigint generated always as identity primary key,
  resep_versi_id bigint not null references resep_versi(id) on delete cascade,
  peran          text   not null check (peran in ('bean','tetap')),
  bahan_id       bigint references bahan(id) on delete restrict,
  jumlah         numeric(12,3) not null check (jumlah > 0),

  constraint slot_bean_kosong check (
    (peran = 'bean'  and bahan_id is null) or
    (peran = 'tetap' and bahan_id is not null)
  )
);

create unique index satu_slot_bean on resep_baris (resep_versi_id) where peran = 'bean';
```

`peran = 'bean'` adalah **slot kosong** yang diisi saat penjualan. Ini yang membuat satu menu
"V60" punya harga berbeda tergantung lot yang dipakai — sesuai kenyataan toko specialty.

Mengubah resep berarti membuat `resep_versi` baru, bukan mengedit yang lama.

`kategori` sengaja `text` tanpa CHECK: CHECK yang ada sekarang mengunci 4 nilai dan menambah
kategori berarti `ALTER TABLE` di produksi.

### 4.4 Rumus harga

```
HPP = produk.biaya_lain
    + Σ (baris tetap : jumlah × harga_bahan(bahan_id, tgl))
    + (slot bean     : jumlah × harga_bahan(lot_dipilih, tgl))

harga_jual = ceil(HPP × (1 + margin) / pembulatan) × pembulatan
```

Identik dengan `calcMenuPrice()` di `js/utils.js:109`, supaya harga tidak berubah di hari
cutover. Rumus ini **hanya ada di SQL** — tidak ditulis ulang di TypeScript. UI membacanya
lewat view `v_harga_produk`.

Untuk `harga_mode = 'tetap'` (buku), `harga_jual = harga_tetap` dan HPP = harga beli barang.

View `v_harga_produk` memaparkan satu baris per pasangan **produk × lot bean yang masih
bersisa** (plus satu baris tanpa lot untuk produk yang resepnya tidak punya slot bean),
berisi `produk_id`, `bahan_bean_id`, `hpp`, dan `harga_jual`. Inilah papan menu yang dibaca
halaman kasir, dan satu-satunya sumber harga yang dipakai UI.

### 4.5 Ledger stok

```sql
create table stok_gerakan (
  id           bigint  generated always as identity primary key,
  bahan_id     bigint  not null references bahan(id) on delete restrict,
  jenis        text    not null check (jenis in
                 ('awal','beli','jual','opname','koreksi','waste','sample')),
  jumlah       numeric(14,3) not null check (jumlah <> 0),   -- + masuk, − keluar
  ref_tabel    text,
  ref_id       bigint,
  catatan      text,
  dicatat_oleh uuid    references pengguna(id),
  terjadi_pada timestamptz not null default now(),

  constraint arah_sesuai_jenis check (
    (jenis in ('awal','beli')           and jumlah > 0) or
    (jenis in ('jual','waste','sample') and jumlah < 0) or
    (jenis in ('opname','koreksi'))
  )
);

create view v_stok_bahan with (security_invoker = true) as
select b.id, b.nama, b.satuan, coalesce(sum(g.jumlah), 0) as stok
from bahan b
left join stok_gerakan g on g.bahan_id = b.id
where b.lacak_stok
group by b.id, b.nama, b.satuan;
```

`opname` = hasil timbang fisik (selisihnya data nyata: susut, tumpah tak tercatat).
`koreksi` = pembatalan salah input. Dipisah karena artinya berbeda di laporan.

`security_invoker = true` wajib: sejak Postgres 15, view menembus RLS secara default.

### 4.6 Uang

```sql
create table kas_wadah (
  id     bigint  generated always as identity primary key,
  nama   text    not null unique,
  jenis  text    not null check (jenis in ('tunai','bank','ewallet')),
  aktif  boolean not null default true
);

create table kas_kategori (
  kode      text primary key,
  nama      text not null,
  tipe_akun text not null check (tipe_akun in
              ('pendapatan','persediaan','beban','ekuitas','transfer')),
  arah      text not null check (arah in ('masuk','keluar','dua_arah'))
);

create table kas_gerakan (
  id            bigint  generated always as identity primary key,
  wadah_id      bigint  not null references kas_wadah(id) on delete restrict,
  kategori_kode text    not null references kas_kategori(kode) on delete restrict,
  jumlah        numeric(14,2) not null check (jumlah <> 0),   -- + masuk, − keluar
  ref_tabel     text,
  ref_id        bigint,
  pasangan_id   bigint  references kas_gerakan(id),
  catatan       text,
  dicatat_oleh  uuid    references pengguna(id),
  shift_id      bigint  references shift(id),
  terjadi_pada  timestamptz not null default now()
);

create table tutup_kasir (
  id           bigint  generated always as identity primary key,
  tanggal      date    not null,
  wadah_id     bigint  not null references kas_wadah(id),
  saldo_sistem numeric(14,2) not null,
  saldo_fisik  numeric(14,2) not null,
  selisih      numeric(14,2) generated always as (saldo_fisik - saldo_sistem) stored,
  catatan      text,
  ditutup_oleh uuid    references pengguna(id),
  unique (tanggal, wadah_id)
);

create view v_saldo_kas with (security_invoker = true) as
select w.id, w.nama, w.jenis, coalesce(sum(g.jumlah), 0) as saldo
from kas_wadah w
left join kas_gerakan g on g.wadah_id = w.id
group by w.id, w.nama, w.jenis;
```

Seed `kas_kategori`:

| kode | nama | tipe_akun | arah |
|---|---|---|---|
| `penjualan` | Penjualan | pendapatan | masuk |
| `belanja_bahan` | Belanja bean & bahan | persediaan | keluar |
| `sewa` | Sewa tempat | beban | keluar |
| `listrik_air` | Listrik & air | beban | keluar |
| `gaji` | Gaji & upah | beban | keluar |
| `internet` | Internet | beban | keluar |
| `perlengkapan` | Perlengkapan & alat | beban | keluar |
| `biaya_admin` | Potongan QRIS / admin bank | beban | keluar |
| `lain_lain` | Lain-lain | beban | keluar |
| `modal_masuk` | Setoran modal | ekuitas | masuk |
| `prive` | Ambil uang pribadi | ekuitas | keluar |
| `saldo_awal` | Saldo awal | ekuitas | dua_arah |
| `transfer` | Pindah antar wadah | transfer | dua_arah |
| `selisih_kas` | Selisih tutup kasir | beban | dua_arah |

Transfer antar wadah selalu **dua baris berpasangan** lewat `pasangan_id`, jumlah berlawanan.

### 4.7 Laba rugi

```
  Pendapatan          Σ transaksi_item.total
− HPP terjual         Σ transaksi_item.hpp_satuan × qty
                      (keduanya hanya dari transaksi dengan dibatalkan_pada IS NULL)
─────────────────
= Laba kotor
− Beban operasional   Σ |kas_gerakan| where tipe_akun = 'beban'
− Susut & waste       Σ |stok_gerakan| × harga lot, jenis in ('waste','sample')
                        + selisih opname yang negatif
─────────────────
= Laba bersih
```

Tiga hal sengaja **tidak** masuk: `persediaan` (belanja bahan bukan biaya sampai terjual),
`ekuitas` (modal dan prive bukan pendapatan/beban), `transfer` (netral). Ketiganya saat ini
tercampur di 853 baris `expenses` berkategori `'Umum'` — sebab langsung mengapa laba tidak
pernah bisa dipercaya.

Baris **susut & waste** adalah biaya yang saat ini tidak terlihat di mana pun: bean hilang
dari stok tanpa pernah muncul sebagai biaya.

Arus kas dihitung terpisah, murni dari `kas_gerakan`.

### 4.8 Transaksi

```sql
create table transaksi (
  id                bigint  generated always as identity primary key,
  nomor             text    not null unique,
  shift_id          bigint  references shift(id),
  wadah_id          bigint  not null references kas_wadah(id) on delete restrict,
  total             numeric(14,2) not null check (total >= 0),
  catatan           text,
  dicatat_oleh      uuid    references pengguna(id),
  client_request_id uuid    unique,
  terjadi_pada      timestamptz not null default now(),
  dibatalkan_pada   timestamptz,
  dibatalkan_oleh   uuid    references pengguna(id),
  alasan_batal      text
);

create table transaksi_item (
  id             bigint  generated always as identity primary key,
  transaksi_id   bigint  not null references transaksi(id)  on delete restrict,
  produk_id      bigint  not null references produk(id)     on delete restrict,
  resep_versi_id bigint  references resep_versi(id)         on delete restrict,
  bahan_bean_id  bigint  references bahan(id)               on delete restrict,
  nama_snapshot  text    not null,
  bean_snapshot  text,
  qty            integer not null check (qty > 0),
  harga_satuan   numeric(12,2) not null check (harga_satuan >= 0),
  hpp_satuan     numeric(12,2) not null check (hpp_satuan >= 0),
  total          numeric(14,2) generated always as (harga_satuan * qty) stored,
  laba           numeric(14,2) generated always as ((harga_satuan - hpp_satuan) * qty) stored
);
```

Tidak ada kolom `payment_method`: **wadah kas adalah metode bayarnya**.

Nomor dari sequence: `TRX-YYYYMMDD-NNNNNN`. Menggantikan `generate_transaction_code()` yang
presisinya hanya sampai detik dan bisa bertabrakan dengan constraint UNIQUE.

Seluruh FK riwayat `ON DELETE RESTRICT` — bahan yang pernah terjual tidak bisa dihapus, hanya
dinonaktifkan. Ini memperbaiki `ON DELETE SET NULL` yang ada sekarang, yang membuat menghapus
satu ingredient menghapus jejaknya dari seluruh riwayat.

## 5. RPC

Semua penulisan ledger melewati RPC. Tidak ada trigger yang menyentuh stok atau kas.

### `buat_transaksi(p_items jsonb, p_wadah_id, p_client_request_id, p_catatan)`

```
0. client_request_id sudah ada?  → kembalikan transaksi lama, berhenti
1. pastikan ada shift terbuka
2. insert transaksi, nomor dari sequence
3. untuk tiap item:
     resolve resep versi aktif pada tanggal transaksi
     HITUNG harga & HPP DI SERVER lewat harga_bahan(...)
     insert transaksi_item (snapshot nama, harga, hpp)
     insert stok_gerakan 'jual' untuk tiap baris resep yang bahannya dilacak
4. insert kas_gerakan 'penjualan' sebesar total ke wadah terpilih
```

Harga dan HPP **tidak diterima dari client**. Saat ini client yang menghitungnya lalu
mengirim (`js/kasir.js` → `create_transaction`), sementara anon key bersifat publik di
`js/api.js:2`.

### `catat_pembelian_bean(nama, roaster, proses, tgl_roast, gram, harga_total, wadah_id)`

```
→ bahan        : baris lot baru (jenis 'bean')
→ bahan_harga  : harga_total / gram, permanen
→ stok_gerakan : 'beli', +gram
→ kas_gerakan  : −harga_total, kategori 'belanja_bahan'
```

Satu kejadian yang sekaligus stok dan uang, dicatat sekali dalam satu transaksi database.

### RPC lain

- `catat_opname(bahan_id, gram_fisik, catatan)` — menulis selisih terhadap `v_stok_bahan`
- `catat_waste(bahan_id, jumlah, jenis, catatan)` — `waste` atau `sample`
- `tutup_kasir_harian(tanggal, wadah_id, saldo_fisik, catatan)` — menulis `tutup_kasir`
  dan, bila ada selisih, satu `kas_gerakan` berkategori `selisih_kas` sehingga saldo sistem
  kembali sama dengan kenyataan
- `transfer_kas(dari_wadah, ke_wadah, jumlah, catatan)` — dua baris berpasangan
- `batalkan_transaksi(transaksi_id, alasan)` — set penanda batal + tulis baris pembalik di
  `stok_gerakan` dan `kas_gerakan`. Bukan DELETE.

## 6. Model akses

```sql
create schema privat;
revoke all on schema privat from public, anon, authenticated;

create function privat.peran_saya() returns text
language sql stable security definer set search_path = privat, public as $$
  select peran from public.pengguna where id = auth.uid() and aktif
$$;
```

Helper diletakkan di schema privat karena Postgres memberi `EXECUTE` ke `PUBLIC` untuk setiap
function baru — sehingga function `SECURITY DEFINER` di `public` otomatis menjadi endpoint
yang bisa dipanggil siapa saja. Produksi saat ini punya 5 function seperti itu.

| Tabel | Kasir | Owner |
|---|---|---|
| `bahan`, `bahan_harga`, `produk`, `resep_*` | baca | penuh |
| `transaksi`, `transaksi_item` | baca + buat (via RPC) | + batalkan |
| `stok_gerakan` | baca; tulis `opname`/`waste`/`sample` | penuh |
| `kas_gerakan`, `kas_wadah` | hanya shift sendiri yang terbuka | penuh |
| `tutup_kasir` | tutup shift sendiri | penuh |
| Laporan laba, modal, prive | tidak sama sekali | penuh |
| `pengguna` | baca diri sendiri | penuh |

Aturan yang mengikat:

- Setiap policy `UPDATE` memakai `USING` **dan** `WITH CHECK`. Tanpa `WITH CHECK`, baris hasil
  update tidak divalidasi — persis cacat `app_settings` yang ditemukan di audit.
- Tabel ledger (`stok_gerakan`, `kas_gerakan`) **tidak punya policy UPDATE/DELETE sama
  sekali**, sehingga sifat append-only dijaga di lapisan database.
- Setiap policy menyebut `TO authenticated` **beserta** predikat kepemilikan. `TO authenticated`
  saja hanya autentikasi, bukan otorisasi.
- Grant ke role `anon` dicabut **hanya pada tabel baru**. Mencabutnya di tabel lama akan
  mematikan aplikasi yang masih dipakai berjualan sampai cutover.
- `EXECUTE` untuk setiap function baru dicabut dari `PUBLIC` lalu diberikan eksplisit.

## 7. Arsitektur aplikasi

```
supabase/
  migrations/              # DDL, sumber kebenaran
  tests/                   # pgTAP
src/
  lib/
    server/supabase.ts     # client sisi server, memakai sesi user (RLS tetap berlaku)
    services/              # satu file per domain, tanpa logika bisnis
      bahan.ts  produk.ts  resep.ts  stok.ts
      transaksi.ts  kas.ts  laporan.ts
    domain/                # fungsi murni tanpa I/O
      keranjang.ts  format.ts
    ui/
    types/db.ts            # hasil generate dari schema
  routes/
    (auth)/masuk/
    (app)/
      kasir/  katalog/  stok/  kas/  laporan/
```

`services/` hanya bicara ke Supabase, `domain/` hanya menghitung, `routes/` hanya merangkai.

Perhitungan HPP dan harga jual **tidak diduplikasi** ke TypeScript; hanya ada di SQL dan
dibaca lewat view.

**Dependency:** `@sveltejs/kit`, `svelte` 5, `vite`, `typescript`,
`@sveltejs/adapter-vercel`, `@supabase/supabase-js`, `@supabase/ssr`, `tailwindcss`,
`vitest`. Versi persis dipastikan saat instalasi, bukan dari ingatan. Font Axiforma yang
sudah ada didaftarkan di tema Tailwind.

## 8. Tahapan

| Tahap | Isi | Selesai kalau |
|---|---|---|
| 0a | Audit schema produksi | ✅ `docs/audit-schema-produksi.md` |
| 0b | Schema baru: 14 tabel, RPC, RLS, seed | pgTAP hijau di stack lokal |
| 1 | SvelteKit + login + kasir + katalog | Bisa berjualan → **cutover** |
| 2 | Stok: beli lot, opname, waste, sample | Ledger dipakai harian |
| 3 | Kas: modal, prive, tutup kasir | Saldo sistem cocok fisik |
| 4 | Laporan: laba bersih, untung per lot, arus kas | — |

Tiap tahap punya plan implementasi sendiri di `docs/plans/`.

### pgTAP wajib di tahap 0b

1. Kasir tidak bisa membaca `kas_gerakan` di luar shiftnya sendiri.
2. `stok_gerakan` dan `kas_gerakan` tidak bisa di-UPDATE atau DELETE oleh peran mana pun.
3. **Satu penjualan menghasilkan tepat satu baris `stok_gerakan` per bahan.** Test ini yang
   mengunci bug potong-dobel agar tidak bisa lahir kembali.
4. `buat_transaksi` dengan `client_request_id` yang sama dua kali menghasilkan satu transaksi.
5. Harga hasil `v_harga_produk` sama dengan harga sistem lama. Diuji lewat tabel fixture
   berisi pasangan (menu, bean, takaran, `fixed_cost`, margin, pembulatan → harga yang
   dihasilkan sistem sekarang), diambil dari 7 menu produksi sebelum cutover. pgTAP tidak
   bisa memanggil `calcMenuPrice()` yang ditulis di JavaScript, jadi yang dibandingkan
   adalah keluarannya, bukan fungsinya.

### Pengembangan di stack lokal

Karena schema baru menumpang project Supabase yang sedang dipakai berjualan (D11), seluruh
pengembangan dan pgTAP dijalankan di stack Supabase lokal. Migration diterapkan ke remote
hanya setelah hijau di lokal.

## 9. Cutover

1. Aplikasi lama dijadikan read-only.
2. Ekspor seluruh data lama menjadi arsip: `transactions`, `transaction_items`, `expenses`,
   `ingredients`, `menu_items`, `recipe_ingredients`, `books`, `app_settings`.
3. Input master:
   - bahan non-bean beserta harganya,
   - lot bean yang masih aktif, dengan **hasil timbang fisik** sebagai `stok_gerakan` jenis
     `awal`,
   - produk dan resep versi 1 (~1–2 jam untuk 7 menu; `fixed_cost` tidak bisa diuraikan
     otomatis karena rinciannya tidak pernah masuk sistem),
   - buku sebagai `bahan` jenis `barang` + `produk` `harga_mode='tetap'`.
4. Saldo awal kas per wadah dari hitung fisik laci dan saldo rekening, sebagai `kas_gerakan`
   berkategori `saldo_awal`.
5. Arahkan domain ke aplikasi baru.

Timbang fisik di langkah 3 sekaligus menyelesaikan 13 bean berstok negatif: titik nolnya
menjadi kenyataan, bukan warisan angka rusak.

`expenses` lama **tidak diimpor** — 853 barisnya berkategori `'Umum'` semua, tidak ada
informasi yang bisa dipulihkan, dan mengimpornya hanya akan mengotori laporan baru.

## 10. Yang sengaja tidak dikerjakan

- **Diskon.** Sistem sekarang tidak punya kolomnya dan 464 transaksi berjalan tanpa itu.
- **Stok bahan non-bean.** Keputusan D5.
- **Catatan dial-in / parameter seduh.** Pemilik menyatakan yang disimpan manual adalah
  takaran dan komposisi, bukan parameter seduh.
- **Pelanggan, piutang, supplier, pembelian ber-PO, retur.** Ada di `terang-pos-office`,
  tidak disebut sebagai kebutuhan di sini.
- **Hotfix bug potong-dobel di produksi.** Keputusan pemilik: dibereskan saat cutover.
- **Build Android/Capacitor.** Dipensiunkan (D1).
- **Multi-outlet.** Satu toko.

## 11. Risiko

| Risiko | Mitigasi |
|---|---|
| Pengembangan menumpang project produksi (D11) | Seluruh pengembangan + pgTAP di stack lokal; migration ke remote hanya setelah hijau; pencabutan grant `anon` **tidak** menyentuh tabel lama |
| Stok terus melenceng sampai cutover | Diterima secara sadar; titik nol dibuat lewat timbang fisik |
| Penyusunan resep di cutover memakan waktu | Dikerjakan sebelum hari-H, bukan pada hari-H |
| Harga jual berubah di mata pelanggan saat cutover | Rumus dipertahankan identik dengan `calcMenuPrice()`; diverifikasi lewat pgTAP no. 5 |
| Tailwind berarti seluruh CSS ditulis ulang | Konsekuensi yang diterima; ruang lingkupnya terbatas pada 6 halaman |
| Ledger tumbuh tanpa snapshot saldo | ~1.400 baris/tahun pada volume sekarang; `sum()` memadai. Snapshot baru relevan di ratusan ribu baris |
