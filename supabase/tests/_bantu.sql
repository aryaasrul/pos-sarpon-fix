-- File ini dipanggil dari test lain lewat \i (bukan test mandiri).
-- Membuat baris di auth.users + public.pengguna, mengembalikan id-nya.
create or replace function tes_buat_pengguna(p_id uuid, p_nama text, p_peran text)
returns uuid language plpgsql as $$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  values (p_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          p_nama || '@uji.local', '', now(), now(), now())
  on conflict (id) do nothing;

  insert into public.pengguna (id, nama, peran) values (p_id, p_nama, p_peran)
  on conflict (id) do update set peran = excluded.peran;

  return p_id;
end;
$$;

-- Berpura-pura menjadi user tertentu: set role + klaim JWT.
create or replace function tes_jadi(p_id uuid)
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_id::text, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;

create or replace function tes_jadi_anon()
returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
end;
$$;

-- npx supabase test db menyapu semua *.sql di supabase/tests secara
-- rekursif dan menjalankan tiap file sebagai skrip pgTAP; file yang tidak
-- punya plan()/finish() dianggap "No plan found" dan membuat seluruh suite
-- gagal. Guard di bawah membuat file ini tetap valid ketika disapu berdiri
-- sendiri, dengan smoke test nyata bahwa ketiga helper di atas berhasil
-- dibuat -- tapi dilewati ketika di-\i dari test lain, sehingga file ini
-- hanya berisi definisi fungsi saat dijalankan di dalam transaksi pemanggil.
-- Setiap pemanggil WAJIB `\set bantu_disertakan on` sebelum `\i`.
\if :{?bantu_disertakan}
\else
begin;
select plan(3);
select has_function('tes_buat_pengguna');
select has_function('tes_jadi');
select has_function('tes_jadi_anon');
select * from finish();
rollback;
\endif
