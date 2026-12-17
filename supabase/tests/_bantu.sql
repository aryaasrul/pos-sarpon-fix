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

-- Ketiga helper di atas lahir di schema public. Terverifikasi lewat
-- pg_proc.proacl bahwa Supabase TIDAK hanya memberi EXECUTE ke pseudo-role
-- PUBLIC pada function baru -- event trigger auto-grant-nya memberi EXECUTE
-- ke anon/authenticated/service_role secara INDIVIDUAL juga (baris proacl
-- menunjukkan `anon=X/postgres` terpisah, bukan cuma `=X/postgres`), persis
-- mekanisme yang sama yang melatarbelakangi tambalan Item A di migration ini
-- untuk harga_bahan()/resep_aktif(). Revoke dari PUBLIC saja TIDAK CUKUP --
-- dibuktikan lewat first-run test db yang gagal di sini sebelum baris anon
-- di bawah ditambahkan (lihat task-14-report.md). Ketiganya HANYA pernah
-- dipanggil sebagai role postgres (superuser, sebelum tes_jadi/tes_jadi_anon
-- mengganti role), tidak pernah dipanggil oleh anon ataupun authenticated,
-- jadi revoke dari keduanya ini tidak mematahkan test manapun.
revoke execute on function tes_buat_pengguna(uuid, text, text) from public;
revoke execute on function tes_jadi(uuid)                      from public;
revoke execute on function tes_jadi_anon()                     from public;
revoke execute on function tes_buat_pengguna(uuid, text, text) from anon, authenticated;
revoke execute on function tes_jadi(uuid)                      from anon, authenticated;
revoke execute on function tes_jadi_anon()                     from anon, authenticated;

-- Sejak 20261217100000_varian_bean_skema setiap lot bean wajib punya varian.
-- Fixture yang menyisipkan lot bean langsung memakai varian tes bersama ini.
create or replace function tes_varian() returns bigint
language plpgsql as $$
declare v bigint;
begin
  select id into v from public.bean_varian where lower(btrim(nama)) = 'varian tes';
  if v is null then
    insert into public.bean_varian (nama, jenis) values ('Varian Tes', 'espresso') returning id into v;
  end if;
  return v;
end;
$$;
revoke execute on function tes_varian() from public, anon, authenticated;

-- Sejak 20261217100100_varian_bean_harga takaran bean diambil dari menu_bean.
-- Fixture lama mendaftarkan Varian Tes ke setiap produk berslot bean dengan
-- takaran = jumlah slot resepnya, sehingga angka HPP/stok lama tetap berlaku.
create or replace function tes_daftarkan_bean() returns void
language sql as $$
  insert into public.menu_bean (produk_id, varian_id, gram)
  select rv.produk_id, tes_varian(), rb.jumlah
  from public.resep_baris rb
  join public.resep_versi rv on rv.id = rb.resep_versi_id
  where rb.peran = 'bean'
  on conflict (produk_id, varian_id) do update set gram = excluded.gram;
$$;
revoke execute on function tes_daftarkan_bean() from public, anon, authenticated;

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
