# Audit Schema Produksi vs Migration

**Tanggal audit:** 2026-09-08
**Project Supabase:** `rnohilsczuqdcsquhpmp` · Postgres 17.4
**Metode:** introspeksi `pg_catalog` + `information_schema` lewat Supabase Management API
(`POST /v1/projects/{ref}/database/query`) dengan Personal Access Token. Read-only —
tidak ada statement yang mengubah database.

**Kenapa dokumen ini ada:** `migrations/000_init_schema.sql` adalah *rekonstruksi*, bukan
rekaman. Headernya sendiri menyatakan disusun dari dokumentasi + pembacaan `js/`, dan
sebagian object dibuat manual lewat Dashboard. Dokumen ini mencatat kondisi sebenarnya
sebagai baseline sebelum perombakan.

---

## 1. Inventaris

| Kategori | Jumlah |
|---|---|
| Schema custom | 0 (hanya `public`) |
| Tabel | 8 — semua RLS aktif |
| View / materialized view | 0 |
| Kolom | 67 |
| Constraint | 21 |
| Index | 30 |
| Trigger (non-internal) | 6 |
| Function | 7 (5 di antaranya `SECURITY DEFINER`) |
| Extension | `pg_stat_statements`, `pgcrypto`, `plpgsql`, `supabase_vault`, `uuid-ossp` |

**Volume data (2026-09-08):**

| Tabel | Baris |
|---|---|
| `transactions` | 464 (2025-08-03 → 2026-09-07) |
| `transaction_items` | 1.391 |
| `expenses` | 853 |
| `books` | 48 |
| `ingredients` | 35 |
| `recipe_ingredients` | 20 |
| `menu_items` | 7 |
| `app_settings` | 2 (`opening_balance=1968000`, `period_start_date=2026-04-20`) |

---

## 2. TEMUAN KRITIS — stok dipotong dua kali

**Status: aktif di produksi. Diputuskan tidak di-hotfix; dibenahi saat cutover.**

Trigger `trg_stock_decrement_on_sale` (AFTER INSERT FOR EACH ROW pada `transaction_items`)
**tidak ada di satu pun file migration**. Migration 005 memang menjatuhkan trigger, tapi
trigger yang berbeda — `update_book_stock` pada tabel `books`.

Akibatnya setiap penjualan mengurangi stok dua kali:

```
create_transaction()
  step 3: INSERT INTO transaction_items ...   → trigger fires        (potong 1×)
  step 4: LOOP ... UPDATE ingredients ...     → RPC potong lagi      (potong 2×)
```

Kedua jalur berjalan tanpa syarat untuk item `menu` yang punya `ingredient_id`.

### Bukti

13 dari 35 ingredient bernilai **negatif**, dan setiap bean yang pernah terjual bernilai
negatif kelipatan 18 (dosis espresso):

| Bean | Stok | Gram terjual (1×) |
|---|---|---|
| Moonbeams espresso blend | −72 | 882 |
| Koeslan sweet pandan | −72 | 756 |
| Beans Hana odyssey | −54 | 882 |
| Signature es kopi susu blend hana | −54 | 234 |
| Milkita by Pinara | −36 | 846 |

Stok negatif **mustahil** kecuali step 4 ikut jalan: trigger memakai `GREATEST(0, ...)`
dan `decrement_ingredient_stock` juga. Satu-satunya jalur tanpa pengaman adalah
`UPDATE ingredients SET current_stock_grams = current_stock_grams - v_grams_total`
di step 4 `create_transaction`.

### Dampak

- **Bean:** stok tembus minus, angka tidak bisa dipakai.
- **Buku:** jalur buku melempar exception (bukan `GREATEST`), sehingga menjual eksemplar
  terakhir selalu gagal — trigger menurunkan ke 0, lalu `decrement_book_stock` melihat
  stok < qty dan membatalkan seluruh transaksi. Konsisten dengan data: 7 penjualan buku
  sepanjang sejarah, 8 buku berstok nol, nol yang minus.
- **Uang tidak terdampak.** `hpp`, `profit_per_item`, dan `total_profit` dihitung di client
  (`js/utils.js:109`) lalu di-snapshot; tidak melewati trigger.

### Konsekuensi untuk desain baru

Perubahan stok harus punya **satu jalur tunggal** — trigger atau RPC, tidak boleh keduanya.
Ini salah satu alasan model ledger dipilih: stok jadi hasil agregasi baris gerakan, bukan
saldo yang di-`UPDATE` dari beberapa tempat.

---

## 3. TEMUAN — input manual rusak sejak 2026-08-15

`js/input-manual.js:54` mengirim `item_id: null`, sementara kolom
`transaction_items.item_id` di produksi adalah **NOT NULL**. Insert akan gagal.

Regresi diperkenalkan commit `139d1f6` (2026-08-15, *"fix input-manual item_id null"*),
yang mengubah nilai dari `0` menjadi `null` berdasarkan `000_init_schema.sql` — file yang
menyatakan kolom ini nullable. Schema sebenarnya berkata lain.

Dampak nyata kecil: hanya 1 transaksi manual sepanjang sejarah (2025-08-03, `item_id=0`).

Catatan tambahan: CHECK constraint `transaction_items_item_type_check` hanya mengizinkan
`'menu'` dan `'book'`. Nilai `'manual'` yang disebut sebagai komentar di
`000_init_schema.sql` **tidak pernah ada** — input manual disimpan sebagai `item_type='menu'`.

---

## 4. Selisih struktur: produksi vs `000_init_schema.sql`

| # | Object | `000_init_schema.sql` | Produksi |
|---|---|---|---|
| 1 | Semua PK | `GENERATED ALWAYS AS IDENTITY` | `serial` (`nextval(...)`) |
| 2 | `transaction_items.profit_total` | tidak ada | **ada**, `GENERATED ALWAYS AS (profit_per_item * quantity) STORED` |
| 3 | `transaction_items.item_id` | nullable ("NULL untuk manual") | **NOT NULL** |
| 4 | `transaction_items.ingredient_id` | "sengaja TANPA FK" | **ada FK** → `ingredients(id)` `ON DELETE SET NULL` |
| 5 | `transaction_items.transaction_id` | NOT NULL | nullable |
| 6 | `transaction_items.item_type` | komentar sebut `menu, book, manual` | CHECK hanya `('menu','book')` |
| 7 | `recipe_ingredients.menu_item_id/ingredient_id` | NOT NULL | nullable |
| 8 | `recipe_ingredients` FK ingredient | `ON DELETE RESTRICT` | `ON DELETE CASCADE` |
| 9 | `ingredients.category` | nullable, tanpa CHECK | NOT NULL + CHECK `('espresso_bean','filter_bean','other')` |
| 10 | `menu_items.category` | nullable, tanpa CHECK | NOT NULL + CHECK `('espresso_based','filter','local_proses','non_coffee')` |
| 11 | `transactions.payment_method` | NOT NULL | nullable, CHECK `('cash','card','ewallet')` |
| 12 | `expenses.id` | `integer` | **`bigint`** |
| 13 | `expenses.name` | nullable | NOT NULL |
| 14 | `expenses.amount` | `NOT NULL DEFAULT 0` | NOT NULL, tanpa default, CHECK `>= 0` |
| 15 | `expenses.created_at` | `now()` | `timezone('utc', now())` |
| 16 | `app_settings.value` | nullable | NOT NULL |
| 17 | `books.isbn` | UNIQUE | UNIQUE (cocok) |
| 18 | `trg_stock_decrement_on_sale` | tidak tercatat | **ada** — lihat bagian 2 |
| 19 | `decrement_ingredient_stock()` | tidak tercatat | ada, `SECURITY DEFINER` |

### Index duplikat

Migration 006 menambahkan index yang sudah ada dengan nama berbeda. Empat pasang redundan
— menambah biaya tulis tanpa manfaat baca:

| Pasangan | |
|---|---|
| `idx_recipe_ingredients_ingredient` | `idx_recipe_ingredients_ingredient_id` |
| `idx_recipe_ingredients_menu` | `idx_recipe_ingredients_menu_item_id` |
| `idx_transaction_items_transaction` | `idx_transaction_items_transaction_id` |
| `idx_transactions_created_at` | `idx_transactions_date` |

---

## 5. Keamanan

**RLS aktif di 8 tabel.** Policy seragam, satu per tabel, nama `"Authenticated access"`:

```sql
FOR ALL TO authenticated
USING (auth.uid() IS NOT NULL)
WITH CHECK (auth.uid() IS NOT NULL)
```

Catatan:

- **Tidak ada otorisasi, hanya autentikasi.** Siapa pun yang login bisa baca, ubah, dan
  hapus baris apa pun di tabel apa pun. Cukup selama pengguna hanya owner; harus dirombak
  begitu barista mendapat akses.
- **`app_settings` tidak punya `WITH CHECK`** (bernilai `null`). Untuk perintah `ALL`,
  baris hasil INSERT/UPDATE tidak divalidasi.
- **Role `anon` memegang `arwdDxtm`** (seluruh privilege tabel) pada semua tabel. Anon key
  bersifat publik — tertanam di `js/api.js:2`. Yang menahan akses hanya RLS; tidak ada
  lapisan kedua. Grant ke `anon` sebaiknya dicabut di desain baru.
- **5 function `SECURITY DEFINER` berada di schema `public`.** Postgres memberi `EXECUTE`
  ke `PUBLIC` secara default, sehingga semuanya callable oleh `anon` dan `authenticated`
  tanpa grant tambahan, dan berjalan menembus RLS.

---

## 6. Catatan data yang relevan untuk desain baru

- **`payment_method`: 464 dari 464 transaksi bernilai `'cash'`.** Nilai `card` dan `ewallet`
  tersedia di CHECK tapi tak pernah dipakai. Perlu dikonfirmasi apakah QRIS memang belum
  ada, atau dicatat sebagai cash.
- **`expenses.category`: 853 dari 853 bernilai `'Umum'`** (total Rp 28.746.442). Kolom
  kategori praktis tidak terpakai — ini sebab langsung kenapa "untung bersih" tidak bisa
  dijawab: tidak ada pemisahan antara belanja bean, biaya operasional, dan prive.
- **`ingredients` menyimpan bean dan non-bean bercampur** (35 baris: bean, sirup, permen).
  CHECK kategorinya hanya `espresso_bean`, `filter_bean`, `other`.
- **`menu_items` hanya 7 baris** dengan `fixed_cost` sebagai lump sum yang dihitung manual.
- **`ingredients.purchase_price` adalah satu angka yang ditimpa.** Tidak ada riwayat harga,
  sehingga harga jual historis tidak bisa direkonstruksi meski `calcMenuPrice()`
  menurunkannya dari sana.

---

## 7. Definisi object yang tidak pernah tercatat di migration

### `trg_decrement_stock_on_sale()` — biang bug bagian 2

```sql
CREATE OR REPLACE FUNCTION public.trg_decrement_stock_on_sale()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF NEW.item_type = 'book' THEN
    UPDATE books
    SET stock_quantity = stock_quantity - NEW.quantity, updated_at = now()
    WHERE id = NEW.item_id AND stock_quantity >= NEW.quantity;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Stok buku tidak mencukupi (book_id=%, qty=%)', NEW.item_id, NEW.quantity;
    END IF;
  ELSIF NEW.item_type = 'menu' AND NEW.ingredient_id IS NOT NULL AND NEW.recipe_qty_grams > 0 THEN
    UPDATE ingredients
    SET current_stock_grams = GREATEST(0, current_stock_grams - (NEW.recipe_qty_grams * NEW.quantity)),
        updated_at = now()
    WHERE id = NEW.ingredient_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Ingredient tidak ditemukan (ingredient_id=%)', NEW.ingredient_id;
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE TRIGGER trg_stock_decrement_on_sale
  AFTER INSERT ON public.transaction_items
  FOR EACH ROW EXECUTE FUNCTION trg_decrement_stock_on_sale();
```

### `generate_transaction_code()`

```sql
CREATE OR REPLACE FUNCTION public.generate_transaction_code()
 RETURNS text LANGUAGE plpgsql
AS $function$
BEGIN
    RETURN 'TRX-' || TO_CHAR(NOW(), 'YYYYMMDD') || '-' || LPAD(EXTRACT(EPOCH FROM NOW())::TEXT, 10, '0');
END;
$function$;
```

> Catatan: presisi kode hanya sampai detik. Dua transaksi dalam detik yang sama akan
> bertabrakan dengan `transactions_transaction_code_key` (UNIQUE). Belum pernah terjadi
> pada volume saat ini (~1,3 transaksi/hari), tapi bukan desain yang aman.

### `decrement_ingredient_stock()`

```sql
CREATE OR REPLACE FUNCTION public.decrement_ingredient_stock(p_ingredient_id integer, p_grams numeric)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER
AS $function$
BEGIN
  UPDATE ingredients
  SET current_stock_grams = GREATEST(0, current_stock_grams - p_grams), updated_at = now()
  WHERE id = p_ingredient_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Ingredient dengan id % tidak ditemukan', p_ingredient_id;
  END IF;
END;
$function$;
```

> Tidak dipanggil dari mana pun — `create_transaction` melakukan `UPDATE` inline.
> Kandidat dead code.

---

## 8. Kesimpulan

`000_init_schema.sql` **tidak layak dipakai sebagai acuan** perancangan schema baru:
19 selisih struktur, satu trigger tak tercatat yang menyebabkan bug produksi aktif, dan
satu regresi yang lahir justru karena mempercayai file itu.

Dokumen ini menggantikannya sebagai baseline. Data mentah introspeksi tersimpan di
scratchpad sesi sebagai `introspect-*.json`.
