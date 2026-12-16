begin;
\set bantu_disertakan on
\i _bantu.sql
select plan(11);

select has_function('public', 'buat_wadah_kas', 'buat_wadah_kas() ada');

select tes_buat_pengguna('84444444-4444-4444-4444-444444444441', 'owner', 'owner');
select tes_buat_pengguna('84444444-4444-4444-4444-444444444442', 'kasir', 'kasir');

select ok(
  not has_function_privilege('anon', 'public.buat_wadah_kas(text,text,numeric)', 'execute'),
  'anon tidak punya EXECUTE di buat_wadah_kas()'
);

select tes_jadi('84444444-4444-4444-4444-444444444442');
select throws_ok($$ select public.buat_wadah_kas('Laci Uji', 'tunai', 0) $$, '42501', null, 'kasir ditolak');
reset role;

select tes_jadi('84444444-4444-4444-4444-444444444441');
select throws_ok($$ select public.buat_wadah_kas('Dompet Uji', 'dompet', 0) $$, 'P0025', null, 'jenis tidak dikenal ditolak');
select throws_ok($$ select public.buat_wadah_kas('Minus Uji', 'tunai', -1) $$, 'P0004', null, 'saldo negatif ditolak');

create temp table w as
  select public.buat_wadah_kas('Laci Uji', 'tunai', 0) as kosong,
         public.buat_wadah_kas('BCA Uji', 'bank', 500000) as isi;
select throws_ok($$ select public.buat_wadah_kas('Laci Uji', 'tunai', 0) $$, '23505', null, 'nama ganda ditolak');
reset role;

select is((select jenis from public.kas_wadah where id = (select isi from w)), 'bank', 'jenis wadah tersimpan');
select is_empty(format($$ select 1 from public.kas_gerakan where wadah_id = %s $$, (select kosong from w)),
  'saldo 0 tidak menulis kas');
select results_eq(
  format($$ select kategori_kode, jumlah from public.kas_gerakan where wadah_id = %s $$, (select isi from w)),
  $$ values ('saldo_awal'::text, 500000::numeric(14,2)) $$,
  'saldo awal tercatat sebagai saldo_awal'
);
select is((select saldo from public.v_saldo_kas where id = (select isi from w)), 500000::numeric,
          'saldo wadah = saldo awal');
select is_empty($$ select 1 from public.kas_wadah where nama in ('Dompet Uji', 'Minus Uji') $$,
  'wadah yang ditolak tidak tersimpan');

select * from finish();
rollback;
