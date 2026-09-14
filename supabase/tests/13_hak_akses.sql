begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(8);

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
-- ---------------------------------------------------------------------------
select is(
  (select coalesce(string_agg(c.relname, ', ' order by c.relname), '')
   from pg_class c
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r'
     and has_table_privilege('anon', c.oid,
           'select,insert,update,delete,truncate,references,trigger')),
  '',
  'anon tidak punya privilege apa pun di tabel manapun di schema public'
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
