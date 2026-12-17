-- create or replace view di 20261217023719_varian_bean_harga tanpa klausa WITH
-- menghapus opsi security_invoker milik v_harga_produk, sehingga view berjalan
-- sebagai pemiliknya dan menembus RLS. Dikembalikan; dikunci oleh
-- 13_hak_akses.sql ("view wajib security_invoker").
alter view public.v_harga_produk set (security_invoker = true);
