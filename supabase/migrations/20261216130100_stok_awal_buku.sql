-- Stok awal buku sekaligus (spec docs/specs/2026-12-16-stok-awal-design.md §4.1).
-- p_baris = [{"bahan_id": <id buku>, "jumlah": <bilangan bulat > 0>}, ...].
-- Semua-atau-tidak-sama-sekali; buku yang sudah punya riwayat stok ditolak
-- (perubahan stoknya lewat opname/pembelian). Tidak menulis kas_gerakan.

create function public.catat_stok_awal_buku(p_baris jsonb)
returns integer
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid   uuid := (select auth.uid());
  v_judul text;
  v_n     integer;
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh mencatat stok awal' using errcode = '42501';
  end if;

  -- 1. Bentuk muatan: array tak kosong, tiap elemen objek dengan bahan_id
  --    bilangan bulat positif dan jumlah bilangan bulat > 0, bahan_id unik.
  if p_baris is null or jsonb_typeof(p_baris) <> 'array' or jsonb_array_length(p_baris) = 0 then
    raise exception 'Isi minimal satu jumlah stok awal' using errcode = 'P0024';
  end if;
  -- CASE menjamin cast ::numeric hanya terjadi setelah tipe JSON-nya pasti
  -- 'number' (urutan evaluasi OR di SQL tidak dijamin).
  if exists (
    select 1 from jsonb_array_elements(p_baris) e
    where case
            when jsonb_typeof(e) <> 'object'
              or jsonb_typeof(e -> 'bahan_id') is distinct from 'number'
              or jsonb_typeof(e -> 'jumlah')   is distinct from 'number' then true
            else (e ->> 'bahan_id')::numeric <= 0
              or (e ->> 'bahan_id')::numeric <> trunc((e ->> 'bahan_id')::numeric)
              or (e ->> 'jumlah')::numeric   <= 0
              or (e ->> 'jumlah')::numeric   <> trunc((e ->> 'jumlah')::numeric)
          end
  ) then
    raise exception 'Jumlah stok awal harus bilangan bulat lebih dari nol' using errcode = 'P0024';
  end if;
  if (select count(*) <> count(distinct (e ->> 'bahan_id')::numeric) from jsonb_array_elements(p_baris) e) then
    raise exception 'Satu buku tercantum lebih dari sekali' using errcode = 'P0024';
  end if;

  -- 2. Setiap baris harus buku.
  if exists (
    select 1 from jsonb_array_elements(p_baris) e
    where not exists (select 1 from public.v_buku v where v.bahan_id = (e ->> 'bahan_id')::bigint)
  ) then
    raise exception 'Ada baris yang bukan buku' using errcode = 'P0022';
  end if;

  -- 3. Buku yang sudah punya riwayat stok ditolak; judul pertama disebut.
  select b.nama into v_judul
  from jsonb_array_elements(p_baris) e
  join public.bahan b on b.id = (e ->> 'bahan_id')::bigint
  where exists (select 1 from public.stok_gerakan g where g.bahan_id = b.id)
  order by b.nama
  limit 1;
  if v_judul is not null then
    raise exception 'Buku "%" sudah punya riwayat stok, pakai opname', v_judul using errcode = 'P0023';
  end if;

  insert into public.stok_gerakan (bahan_id, jenis, jumlah, ref_tabel, ref_id, catatan, dicatat_oleh)
  select (e ->> 'bahan_id')::bigint, 'awal', (e ->> 'jumlah')::numeric,
         'bahan', (e ->> 'bahan_id')::bigint, 'Stok awal', v_uid
  from jsonb_array_elements(p_baris) e;
  get diagnostics v_n = row_count;

  return v_n;
end;
$$;

revoke execute on function public.catat_stok_awal_buku(jsonb) from public;
revoke execute on function public.catat_stok_awal_buku(jsonb) from anon;
grant  execute on function public.catat_stok_awal_buku(jsonb) to authenticated;
