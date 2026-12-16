-- Arsipkan tabel dan function aplikasi lama menjadi read-only.
-- Spec: docs/specs/2026-12-16-arsip-data-lama-design.md (A1–A9).
--
-- PENTING: sejak migration ini dijalankan, aplikasi lama TIDAK BISA mencatat penjualan,
-- pengeluaran, atau mengubah stok lagi. Jalankan hanya pada hari peralihan, setelah data
-- master hasil hitung fisik sudah dimasukkan ke aplikasi baru (docs/runbook-peralihan.md).
--
-- Kenapa dijaga dengan to_regclass / to_regprocedure:
--   Tabel lama hanya ada di remote (riwayat migration April). Di stack lokal tabel itu tidak
--   pernah dibuat, jadi setiap pernyataan di sini melewati objek yang tidak ada dan migration
--   menjadi no-op di lokal.
--
-- Kenapa SELECT authenticated disisakan:
--   Data lama adalah backup (A1, A3). Pengguna yang login masih bisa membacanya lewat
--   Dashboard Supabase atau aplikasi lama. anon (kunci publik) kehilangan semua hak.
--
-- Kenapa function ikut dicabut:
--   create_transaction, decrement_*, trg_decrement_stock_on_sale, dan get_dashboard_stats
--   berjalan sebagai SECURITY DEFINER. Function seperti itu tetap bisa menulis (atau membaca
--   untuk anon) walau hak tabelnya sudah dicabut. EXECUTE dicabut dari public juga, karena
--   anon dan authenticated mewarisi hak dari public.
--
-- Tidak ada baris yang dihapus atau diubah. update_updated_at_column() tidak disentuh: function
-- itu generik, dan tabel yang memakainya sudah tidak bisa ditulis. Semua REVOKE dan COMMENT
-- idempoten, jadi migration ini aman bila terjalankan dua kali.

do $$
declare
  t   text;
  sq  text;
  f   text;
begin
  foreach t in array array[
    'transactions', 'transaction_items', 'expenses', 'ingredients',
    'menu_items', 'recipe_ingredients', 'books', 'app_settings'
  ] loop
    continue when to_regclass(format('public.%I', t)) is null;

    execute format('revoke all on table public.%I from anon', t);
    execute format(
      'revoke insert, update, delete, truncate, references, trigger on table public.%I from authenticated',
      t
    );

    -- Sequence milik tabel (serial/identity). Dicari lewat pg_depend, bukan
    -- pg_get_serial_sequence: app_settings tidak punya kolom id.
    for sq in
      select format('%I.%I', sn.nspname, s.relname)
      from pg_depend d
      join pg_class s      on s.oid = d.objid and s.relkind = 'S'
      join pg_namespace sn on sn.oid = s.relnamespace
      where d.classid = 'pg_class'::regclass
        and d.refobjid = to_regclass(format('public.%I', t))
        and d.deptype in ('a', 'i')
    loop
      execute format('revoke all on sequence %s from anon, authenticated', sq);
    end loop;

    execute format(
      'comment on table public.%I is %L',
      t, 'ARSIP aplikasi lama — read-only sejak ' || current_date
    );
  end loop;

  foreach f in array array[
    'public.create_transaction(numeric, numeric, text, jsonb, text)',
    'public.decrement_ingredient_stock(integer, numeric)',
    'public.decrement_book_stock(integer, integer)',
    'public.trg_decrement_stock_on_sale()',
    'public.generate_transaction_code()',
    'public.get_dashboard_stats(timestamp with time zone, timestamp with time zone)'
  ] loop
    continue when to_regprocedure(f) is null;
    execute format(
      'revoke execute on function %s from public, anon, authenticated',
      to_regprocedure(f)
    );
  end loop;
end
$$;
