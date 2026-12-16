-- Cek hak arsip aplikasi lama. HANYA BACA: tidak ada pernyataan yang mengubah apa pun.
--
-- Setiap baris = satu hak pada satu objek untuk satu peran, dengan nilai sekarang (ada) dan
-- nilai yang diharapkan setelah migration *_arsipkan_tabel_lama.sql dijalankan (seharusnya).
-- Query terakhir meringkasnya menjadi satu angka:
--   salah = 0   -> tabel lama sudah terkunci, arsip tetap terbaca, tabel baru tidak terganggu
--   salah > 0   -> belum terkunci (atau ada yang meleset); lihat rincian di query pertama
--
-- Objek yang tidak ada (mis. di stack lokal, tempat tabel lama memang tidak dibuat) dilewati.

with
tabel_lama(nama) as (values
  ('transactions'), ('transaction_items'), ('expenses'), ('ingredients'),
  ('menu_items'), ('recipe_ingredients'), ('books'), ('app_settings')
),
fungsi_lama(sig) as (values
  ('public.create_transaction(numeric, numeric, text, jsonb, text)'),
  ('public.decrement_ingredient_stock(integer, numeric)'),
  ('public.decrement_book_stock(integer, integer)'),
  ('public.trg_decrement_stock_on_sale()'),
  ('public.generate_transaction_code()'),
  ('public.get_dashboard_stats(timestamp with time zone, timestamp with time zone)')
),
peran(nama) as (values ('anon'), ('authenticated')),
hak_tabel(nama) as (values
  ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')
),
hak_sequence(nama) as (values ('USAGE'), ('SELECT'), ('UPDATE')),
tabel_ada as (
  select 'public.' || nama as objek from tabel_lama
  where to_regclass('public.' || nama) is not null
),
-- Sequence milik tabel lama (serial/identity), dicari lewat pg_depend.
sequence_ada as (
  select format('%I.%I', sn.nspname, sq.relname) as objek
  from tabel_ada t
  join pg_depend d on d.refobjid = to_regclass(t.objek) and d.classid = 'pg_class'::regclass
                  and d.deptype in ('a', 'i')
  join pg_class sq on sq.oid = d.objid and sq.relkind = 'S'
  join pg_namespace sn on sn.oid = sq.relnamespace
),
fungsi_ada as (
  select sig as objek from fungsi_lama where to_regprocedure(sig) is not null
),
rincian as (
  select t.objek, p.nama as peran, h.nama as hak,
         has_table_privilege(p.nama, t.objek, h.nama) as ada,
         (p.nama = 'authenticated' and h.nama = 'SELECT') as seharusnya
  from tabel_ada t cross join peran p cross join hak_tabel h
  union all
  select s.objek, p.nama, h.nama,
         has_sequence_privilege(p.nama, s.objek, h.nama), false
  from sequence_ada s cross join peran p cross join hak_sequence h
  union all
  select f.objek, p.nama, 'EXECUTE',
         has_function_privilege(p.nama, f.objek, 'EXECUTE'), false
  from fungsi_ada f cross join peran p
  union all
  -- Baris kontrol: tabel baru tidak boleh ikut terkunci.
  select k.objek, 'authenticated', 'SELECT',
         has_table_privilege('authenticated', k.objek, 'SELECT'), true
  from (values ('public.transaksi'), ('public.produk')) k(objek)
  where to_regclass(k.objek) is not null
)
select objek, peran, hak, ada, seharusnya
from rincian
order by (ada <> seharusnya) desc, objek, peran, hak;

-- Ringkasan
with
tabel_lama(nama) as (values
  ('transactions'), ('transaction_items'), ('expenses'), ('ingredients'),
  ('menu_items'), ('recipe_ingredients'), ('books'), ('app_settings')
),
fungsi_lama(sig) as (values
  ('public.create_transaction(numeric, numeric, text, jsonb, text)'),
  ('public.decrement_ingredient_stock(integer, numeric)'),
  ('public.decrement_book_stock(integer, integer)'),
  ('public.trg_decrement_stock_on_sale()'),
  ('public.generate_transaction_code()'),
  ('public.get_dashboard_stats(timestamp with time zone, timestamp with time zone)')
),
peran(nama) as (values ('anon'), ('authenticated')),
hak_tabel(nama) as (values
  ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')
),
hak_sequence(nama) as (values ('USAGE'), ('SELECT'), ('UPDATE')),
tabel_ada as (
  select 'public.' || nama as objek from tabel_lama
  where to_regclass('public.' || nama) is not null
),
-- Sequence milik tabel lama (serial/identity), dicari lewat pg_depend.
sequence_ada as (
  select format('%I.%I', sn.nspname, sq.relname) as objek
  from tabel_ada t
  join pg_depend d on d.refobjid = to_regclass(t.objek) and d.classid = 'pg_class'::regclass
                  and d.deptype in ('a', 'i')
  join pg_class sq on sq.oid = d.objid and sq.relkind = 'S'
  join pg_namespace sn on sn.oid = sq.relnamespace
),
fungsi_ada as (
  select sig as objek from fungsi_lama where to_regprocedure(sig) is not null
),
rincian as (
  select has_table_privilege(p.nama, t.objek, h.nama) as ada,
         (p.nama = 'authenticated' and h.nama = 'SELECT') as seharusnya
  from tabel_ada t cross join peran p cross join hak_tabel h
  union all
  select has_sequence_privilege(p.nama, s.objek, h.nama), false
  from sequence_ada s cross join peran p cross join hak_sequence h
  union all
  select has_function_privilege(p.nama, f.objek, 'EXECUTE'), false
  from fungsi_ada f cross join peran p
  union all
  select has_table_privilege('authenticated', k.objek, 'SELECT'), true
  from (values ('public.transaksi'), ('public.produk')) k(objek)
  where to_regclass(k.objek) is not null
)
select count(*) filter (where ada <> seharusnya) as salah,
       count(*) as total_baris
from rincian;
