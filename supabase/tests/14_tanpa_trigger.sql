begin;
select plan(3);

-- ---------------------------------------------------------------------------
-- Penjagaan utama: SELURUH schema public, bukan daftar nama tabel.
--
-- Dua assertion di bawah hanya melihat empat tabel. Trigger pemotong stok
-- yang dipasang di bahan, resep_baris, atau tutup_kasir lolos seluruhnya --
-- padahal trigger tak tercatat yang memotong stok DI LUAR RPC persis itulah
-- bug yang jadi alasan seluruh rombak ini ada (trg_stock_decrement_on_sale).
-- Dibalik jadi daftar-putih: satu-satunya trigger non-internal yang boleh ada
-- di schema public adalah dua penolak UPDATE/DELETE ledger. Apa pun yang
-- muncul selain itu, di tabel mana pun, membuat assertion ini merah dengan
-- menyebut nama tabel dan trigger-nya.
--
-- tgisinternal difilter karena Postgres membuat constraint trigger internal
-- untuk setiap foreign key; tanpa filter itu assertion ini merah palsu.
-- ---------------------------------------------------------------------------
select is(
  (select coalesce(string_agg(c.relname || '.' || t.tgname, ', ' order by c.relname, t.tgname), '')
   from pg_trigger t
   join pg_class c on c.oid = t.tgrelid
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and not t.tgisinternal),
  'kas_gerakan.kas_gerakan_append_only, stok_gerakan.stok_gerakan_append_only',
  'satu-satunya trigger di schema public adalah dua penolak UPDATE/DELETE ledger'
);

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
