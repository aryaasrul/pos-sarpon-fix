begin;
select plan(2);

-- Bug produksi 2026-09: trigger trg_stock_decrement_on_sale pada transaction_items
-- berjalan bersamaan dengan pengurangan stok di dalam RPC, sehingga setiap
-- penjualan memotong stok dua kali. Di schema baru, penulisan stok hanya boleh
-- terjadi di dalam RPC -- tidak ada trigger sama sekali di tabel transaksi.
--
-- Ditulis dengan string_agg (bukan count polos) supaya pesan kegagalan
-- menyebut nama trigger yang bermasalah, pola yang sama dengan
-- tests/13_hak_akses.sql. tgisinternal difilter karena Postgres otomatis
-- membuat internal constraint trigger untuk setiap foreign key -- tanpa
-- filter ini test akan gagal palsu pada tabel manapun yang punya FK.
select is(
  (select coalesce(string_agg(c.relname || '.' || t.tgname, ', ' order by c.relname, t.tgname), '')
   from pg_trigger t
   join pg_class c on c.oid = t.tgrelid
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relname in ('transaksi', 'transaksi_item')
     and not t.tgisinternal),
  '',
  'tidak ada trigger pada transaksi maupun transaksi_item'
);

-- Ledger hanya boleh punya trigger penolak UPDATE/DELETE, tidak lebih.
select is(
  (select coalesce(string_agg(c.relname || '.' || t.tgname, ', ' order by c.relname, t.tgname), '')
   from pg_trigger t
   join pg_class c on c.oid = t.tgrelid
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relname in ('stok_gerakan', 'kas_gerakan')
     and not t.tgisinternal
     and t.tgname not in ('stok_gerakan_append_only', 'kas_gerakan_append_only')),
  '',
  'ledger tidak punya trigger selain penolak UPDATE/DELETE'
);

select * from finish();
rollback;
