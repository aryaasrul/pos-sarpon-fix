begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(12);

-- ---------------------------------------------------------------------------
-- Objek UMPAN untuk menguji ALTER DEFAULT PRIVILEGES.
--
-- Tiga guard katalog di bawah memeriksa objek yang ADA. Itu tidak cukup:
-- yang memberi anon privilege penuh bukan grant per objek melainkan default
-- privilege Supabase (pg_default_acl: anon=arwdDxtm untuk tabel/view,
-- anon=rwU untuk sequence), sehingga objek yang DIBUAT NANTI lahir dengan
-- anon memegang segalanya lagi -- dan lockdown yang berupa daftar nama tidak
-- akan pernah menangkapnya. Tiga objek di bawah dibuat di dalam transaksi
-- test ini (ikut ter-rollback) supaya ketiga guard itu memeriksa objek yang
-- BARU LAHIR, bukan cuma objek yang sudah sempat direvoke satu per satu.
--
-- Diverifikasi langsung sebelum tambalannya ada: tanpa `alter default
-- privileges ... revoke all ... from anon` di 20260912154519_kunci_hak_akses.sql,
-- ketiga objek ini lahir dengan anon=arwdDxtm / anon=rwU dan ketiga guard
-- berubah merah.
--
-- FUNCTION sengaja TIDAK diberi objek umpan, dan itu bukan kelalaian:
-- PostgreSQL memberi EXECUTE ke pseudo-role PUBLIC pada setiap function baru
-- dan anon mewarisi PUBLIC, sehingga function umpan akan merah bukan karena
-- default privilege anon bocor melainkan karena lubang PUBLIC yang belum
-- ditutup (lihat catatan "SISA LUBANG YANG DIKETAHUI" di
-- 20260912154519_kunci_hak_akses.sql -- menutupnya butuh ALTER DEFAULT
-- PRIVILEGES global lintas schema, keputusan yang ditunda). Guard function di
-- bawah tetap memeriksa SETIAP function yang benar-benar ada di schema public,
-- dan itulah yang memaksa konvensi "revoke dari public lalu grant eksplisit"
-- tetap dijalankan.
-- ---------------------------------------------------------------------------
create table public.uji_default_privilege_tabel (id int);
create view public.uji_default_privilege_view with (security_invoker = true) as
  select 1 as x;
create sequence public.uji_default_privilege_seq;

-- ---------------------------------------------------------------------------
-- Jaga-jaga menyeluruh untuk TABLE: versi sebelumnya mendaftar 14 nama tabel
-- secara eksplisit dan memfilter role_table_grants.grantee = 'anon'. Dua
-- masalah: (1) tabel ke-15 yang ditambah nanti mewarisi anon=arwdDxtm dari
-- pg_default_acl secara otomatis dan tidak akan pernah tertangkap test yang
-- berbasis daftar nama; (2) grantee = 'anon' tidak melihat privilege yang
-- diwariskan lewat pseudo-role PUBLIC (persis kasus tes_buat_pengguna dkk.
-- di _bantu.sql). Ditulis ulang sebagai query katalog pg_class +
-- has_table_privilege, pola yang sama dengan guard function dan sequence
-- di bawah -- otomatis mencakup tabel yang belum ada saat ditulis, dan
-- pesan kegagalannya menyebut nama relasi yang bermasalah.
--
-- relkind DIPERLEBAR dari 'r' saja ke ('r','v','m','p'): sebuah VIEW Stage 1
-- mewarisi anon=arwdDxtm dari pg_default_acl persis seperti tabel (Postgres
-- memakai defaclobjtype 'r' untuk keduanya), tapi filter lama relkind = 'r'
-- tidak akan pernah melihatnya -- tiga view yang sudah ada aman hanya karena
-- direvoke satu per satu lewat daftar nama. Materialized view ('m') dan tabel
-- terpartisi ('p') ikut dimasukkan dengan alasan yang sama.
-- ---------------------------------------------------------------------------
select is(
  (select coalesce(string_agg(c.relname, ', ' order by c.relname), '')
   from pg_class c
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind in ('r', 'v', 'm', 'p')
     and has_table_privilege('anon', c.oid,
           'select,insert,update,delete,truncate,references,trigger')),
  '',
  'anon tidak punya privilege apa pun di tabel/view manapun di schema public'
);

-- ---------------------------------------------------------------------------
-- Jaga-jaga menyeluruh: anon tidak boleh punya EXECUTE di FUNCTION apapun di
-- schema public, ditulis sebagai query katalog (bukan daftar nama) supaya
-- otomatis mencakup function yang belum ada saat test ini ditulis. Kalau ada
-- yang menambah function di Stage 1 dan lupa revoke anon, test ini merah --
-- dan pesan kegagalannya menyebut nama function yang bermasalah, bukan cuma
-- angka, lewat regprocedure di dalam string_agg().
-- ---------------------------------------------------------------------------
select is(
  (select coalesce(string_agg(p.oid::regprocedure::text, ', ' order by p.oid::regprocedure::text), '')
   from pg_proc p
   join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and has_function_privilege('anon', p.oid, 'execute')),
  '',
  'anon tidak punya EXECUTE di function manapun di schema public'
);

-- ---------------------------------------------------------------------------
-- Jaga-jaga menyeluruh untuk SEQUENCE: `revoke all on table` tidak menyentuh
-- sequence implisit kolom identity (mis. bahan_id_seq) -- itu objek katalog
-- terpisah, dan Supabase memberi anon rwU (SELECT+UPDATE+USAGE) di situ
-- lewat mekanisme default privilege yang sama seperti Item A untuk function.
--
-- Sumbernya SENGAJA pg_sequences, bukan pg_class dengan relkind = 'S' yang
-- disaring bareng has_sequence_privilege() di WHERE yang sama: Postgres
-- tidak menjamin urutan evaluasi klausa WHERE, jadi planner boleh saja
-- mengevaluasi has_sequence_privilege() pada baris relkind lain SEBELUM
-- filter relkind = 'S' sempat menyaringnya -- itu melempar error "... is
-- not a sequence" alih-alih hasil boolean. pg_sequences sudah HANYA berisi
-- sequence, jadi tidak ada filter tipe yang perlu dibarengkan dengan
-- pemanggilan fungsi privilege-nya -- race itu tidak mungkin terjadi.
-- ---------------------------------------------------------------------------
select is(
  (select coalesce(string_agg(s.sequencename, ', ' order by s.sequencename), '')
   from pg_sequences s
   where s.schemaname = 'public'
     and has_sequence_privilege('anon',
           (quote_ident(s.schemaname) || '.' || quote_ident(s.sequencename))::regclass,
           'select,update,usage')),
  '',
  'anon tidak punya privilege apa pun di sequence manapun di schema public'
);

-- ---------------------------------------------------------------------------
-- Mengunci lapisan grant milik AUTHENTICATED untuk kelima tabel ledger.
--
-- Semua guard di atas membuktikan anon tidak punya apa-apa. Tidak ada satu
-- pun yang mengunci authenticated -- padahal setelah kunci_hak_akses.sql
-- ada EMPAT invariant yang bertumpu tepat di lapisan itu:
--   * stok_gerakan/kas_gerakan hanya boleh ditulis lewat RPC SECURITY
--     DEFINER; policy insert-nya (stok_gerakan_catat_manual,
--     kas_gerakan_kelola) sengaja dibiarkan hidup tapi jadi tak terjangkau
--     karena grant INSERT-nya dicabut;
--   * transaksi & transaksi_item hanya lahir dari buat_transaksi();
--   * pembatalan penjualan wajib lewat baris pembalik -- policy
--     transaksi_batal MASIH AKTIF dan mengizinkan UPDATE, jadi yang benar-
--     benar menutup jalur "batalkan tanpa pembalikan" hanyalah tidak adanya
--     grant UPDATE. Satu `grant update on public.transaksi to authenticated`
--     membuka lubang itu kembali tanpa mengubah satu baris policy pun;
--   * tutup_kasir hanya ditulis tutup_kasir_harian().
-- Ditulis sebagai cross join ke daftar privilege supaya pesan kegagalannya
-- menyebut tabel DAN privilege yang bocor, bukan sekadar "not ok".
-- ---------------------------------------------------------------------------
select is(
  (select coalesce(string_agg(c.relname || '.' || p.priv, ', '
                              order by c.relname, p.priv), '')
   from pg_class c
   join pg_namespace n on n.oid = c.relnamespace
   cross join unnest(array['insert','update','delete','truncate',
                           'references','trigger']) as p(priv)
   where n.nspname = 'public'
     and c.relname in ('stok_gerakan', 'kas_gerakan', 'transaksi',
                       'transaksi_item', 'tutup_kasir')
     and has_table_privilege('authenticated', c.oid, p.priv)),
  '',
  'authenticated tidak punya privilege tulis apa pun di kelima tabel ledger'
);

-- Pasangan anti-hampa dari assertion di atas: tanpa ini, mencabut SELECT
-- sekalian pun akan membuat assertion di atas tetap hijau.
select is(
  (select coalesce(string_agg(c.relname, ', ' order by c.relname), '')
   from pg_class c
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relname in ('stok_gerakan', 'kas_gerakan', 'transaksi',
                       'transaksi_item', 'tutup_kasir')
     and not has_table_privilege('authenticated', c.oid, 'select')),
  '',
  'authenticated tetap punya SELECT di kelima tabel ledger'
);

-- ---------------------------------------------------------------------------
-- v_saldo_kas TIDAK boleh terbaca authenticated sama sekali. View itu wajib
-- security_invoker, jadi sum()-nya berjalan di bawah kas_gerakan_baca: untuk
-- kasir ia tetap mengembalikan satu baris, dengan saldo yang SALAH (terbukti:
-- saldo sebenarnya 1.000.000, kasir melihat 0). Angka uang yang dikarang
-- lebih berbahaya daripada penolakan.
-- ---------------------------------------------------------------------------
select is(
  (select coalesce(string_agg(p.priv, ', ' order by p.priv), '')
   from unnest(array['select','insert','update','delete','truncate',
                     'references','trigger']) as p(priv)
   where has_table_privilege('authenticated', 'public.v_saldo_kas', p.priv)),
  '',
  'authenticated tidak punya privilege apa pun di v_saldo_kas'
);

-- kasir tidak boleh melihat kas milik owner
select tes_buat_pengguna('99999999-9999-9999-9999-999999999999', 'owner', 'owner');
select tes_buat_pengguna('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'kasir', 'kasir');
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (607, 'Laci', 'tunai');
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, dicatat_oleh)
  values (607, 'modal_masuk', 5000000, '99999999-9999-9999-9999-999999999999');

select tes_jadi('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
select is( (select count(*)::int from public.kas_gerakan), 0,
           'kasir tidak melihat kas_gerakan milik owner' );

-- Bukti perilaku dari pencabutan grant di atas: kasir DITOLAK, bukan diberi
-- angka 0 yang kelihatan seperti jawaban. Saldo wadah 607 sebenarnya
-- 5.000.000.
select throws_ok(
  $$ select saldo from public.v_saldo_kas where id = 607 $$,
  '42501', null, 'kasir ditolak saat membaca v_saldo_kas, bukan diberi saldo salah'
);

-- kasir tidak boleh mengubah master data
select throws_ok(
  $$ insert into public.produk (nama, kategori) values ('Curang', 'x') $$,
  '42501', null, 'kasir tidak boleh menambah produk'
);
select throws_ok(
  $$ insert into public.bahan (nama, jenis, satuan) values ('Curang', 'non_bean', 'pcs') $$,
  '42501', null, 'kasir tidak boleh menambah bahan'
);
reset role;

select tes_jadi('99999999-9999-9999-9999-999999999999');
select is( (select count(*)::int from public.kas_gerakan), 1,
           'owner melihat seluruh kas_gerakan' );
reset role;

-- view wajib security_invoker
select is(
  (select count(*)::int from pg_class c
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'v'
     and not coalesce((select option_value::boolean
                       from pg_options_to_table(c.reloptions)
                       where option_name = 'security_invoker'), false)),
  0,
  'semua view memakai security_invoker'
);

select * from finish();
rollback;
