# Runbook hari peralihan ke aplikasi baru

Dasar: [`docs/specs/2026-12-16-arsip-data-lama-design.md`](specs/2026-12-16-arsip-data-lama-design.md) §5.
Project Supabase produksi: `sarpon-pos` (`rnohilsczuqdcsquhpmp`).

> **Peringatan.** Server lokal `pos-produksi` (port 5174, `vite dev --mode produksi`) tersambung ke
> database produksi. Setiap tombol simpan di sana menulis data sungguhan. Matikan bila tidak dipakai.

## Sebelum hari-H

- [ ] 1. Susun 7 produk dan resep versi 1 di aplikasi baru (menu **Katalog → Produk**). Boleh dikerjakan beberapa hari sebelumnya; aplikasi lama tetap jalan.

## Hari-H

- [ ] 2. Toko berhenti mencatat di aplikasi lama. Catat jumlah transaksi terakhir:
      `select count(*) from transactions;` (di SQL Editor). Tulis angkanya: ______
- [ ] 3. Hitung fisik:
  - [ ] timbang setiap lot bean yang masih ada (gram),
  - [ ] hitung stok setiap judul buku,
  - [ ] hitung uang di laci,
  - [ ] cek saldo rekening / QRIS.
- [ ] 4. Input master di aplikasi baru (semuanya tidak mengubah kas kecuali saldo awal wadah):
  - [ ] wadah kas (laci, rekening, QRIS) beserta saldo awal hasil hitung langkah 3:
        **Kas → + Tambah wadah kas**,
  - [ ] setiap lot bean dengan berat timbangan dan harga per gram:
        **Katalog → Bahan → + Stok awal lot bean**,
  - [ ] bahan non-bean beserta harganya (sudah diisi 16 Des 2026; cek ulang harganya),
  - [ ] stok semua buku sekaligus: **Katalog → Buku → Stok awal**, isi jumlah hasil hitung,
        lalu **Simpan stok awal**. Koreksi sesudahnya lewat opname (**Stok**).
- [ ] 5. Kunci data lama. **Sejak langkah ini aplikasi lama tidak bisa mencatat apa pun.**
  - [ ] Buka SQL Editor project `sarpon-pos`, tempel seluruh isi
        `supabase/migrations/20261216093000_arsipkan_tabel_lama.sql`, jalankan.
  - [ ] Tandai versinya sebagai sudah diterapkan:

        npx supabase@2.117.0 migration repair --status applied 20261216093000 --project-ref rnohilsczuqdcsquhpmp

- [ ] 6. Cek penguncian:
  - [ ] Jalankan `supabase/snippets/cek-arsip-tabel-lama.sql` di SQL Editor. Query ringkasan terakhir harus `salah = 0` (sebelum dikunci nilainya 158).
  - [ ] `select count(*) from transactions;` masih mengembalikan angka dari langkah 2 (arsip tetap terbaca).
- [ ] 7. Merge ke `main`, deploy, arahkan domain ke aplikasi baru.
- [ ] 8. Buka shift pertama dan catat satu transaksi uji kecil; batalkan lewat **Riwayat** bila perlu.

## Kalau perlu membatalkan penguncian

Hanya bila hari peralihan batal dan toko harus kembali ke aplikasi lama. Jalankan di SQL Editor:

```sql
grant all on table
  public.transactions, public.transaction_items, public.expenses, public.ingredients,
  public.menu_items, public.recipe_ingredients, public.books, public.app_settings
to anon, authenticated;

grant all on sequence
  public.transactions_id_seq, public.transaction_items_id_seq, public.expenses_id_seq,
  public.ingredients_id_seq, public.menu_items_id_seq, public.recipe_ingredients_id_seq,
  public.books_id_seq
to anon, authenticated;

grant execute on function
  public.create_transaction(numeric, numeric, text, jsonb, text),
  public.decrement_ingredient_stock(integer, numeric),
  public.decrement_book_stock(integer, integer),
  public.trg_decrement_stock_on_sale(),
  public.generate_transaction_code(),
  public.get_dashboard_stats(timestamp with time zone, timestamp with time zone)
to public, anon, authenticated;
```

Lalu jalankan skrip cek: `salah` harus kembali 158. Komentar `ARSIP …` pada tabel boleh dibiarkan
atau dihapus dengan `comment on table public.<nama> is null;`.
