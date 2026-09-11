-- HPP = biaya_lain + Σ(baris tetap) + (slot bean × harga lot yang dipilih).
-- Rumus ini HANYA ada di SQL; tidak diduplikasi ke TypeScript.
--
-- Catatan penyimpangan dari draf brief: draf awal membungkus suku bean dengan
-- coalesce(..., 0) tanpa syarat, sehingga bean yang TIDAK punya baris harga
-- (harga_bahan() mengembalikan NULL) ikut tercoalesce jadi 0 -- HPP diam-diam
-- menganggap biji kopi itu gratis alih-alih melaporkan harga tak diketahui.
-- Versi di bawah membedakan dua kasus lewat exists():
--   * resep memang tidak punya slot bean (mis. produk 'tetap'/buku)  -> 0
--   * slot bean ADA tapi harga_bahan() untuk lot yang dipilih NULL  -> NULL,
--     merambat ke HPP dan harga_jual, bukan disamarkan jadi 0.
create function public.hitung_hpp(
  p_produk_id     bigint,
  p_bahan_bean_id bigint,
  p_tanggal       date default current_date
) returns numeric
language sql stable security invoker set search_path = public, pg_temp as $$
  select
    p.biaya_lain
    + coalesce((
        select sum(rb.jumlah * public.harga_bahan(rb.bahan_id, p_tanggal))
        from public.resep_baris rb
        where rb.resep_versi_id = public.resep_aktif(p_produk_id, p_tanggal)
          and rb.peran = 'tetap'
      ), 0)
    + (
        select case
          when not exists (
            select 1 from public.resep_baris rb
            where rb.resep_versi_id = public.resep_aktif(p_produk_id, p_tanggal)
              and rb.peran = 'bean'
          ) then 0
          else (
            select rb.jumlah * public.harga_bahan(p_bahan_bean_id, p_tanggal)
            from public.resep_baris rb
            where rb.resep_versi_id = public.resep_aktif(p_produk_id, p_tanggal)
              and rb.peran = 'bean'
              and p_bahan_bean_id is not null
          )
        end
      )
  from public.produk p
  where p.id = p_produk_id
$$;

-- harga_mode = 'tetap' (mis. buku): harga_jual = harga_tetap, margin & pembulatan
-- diabaikan sepenuhnya -- HPP-nya sendiri tetap dihitung lewat hitung_hpp() di
-- atas (baris resep 'tetap' yang menunjuk ke bahan berjenis 'barang').
create function public.hitung_harga_jual(p_produk_id bigint, p_hpp numeric)
returns numeric
language sql stable security invoker set search_path = public, pg_temp as $$
  select case
    when p.harga_mode = 'tetap' then p.harga_tetap
    else ceil(p_hpp * (1 + p.margin) / p.pembulatan) * p.pembulatan
  end
  from public.produk p
  where p.id = p_produk_id
$$;

-- Papan menu: satu baris per pasangan produk × lot bean yang masih bersisa,
-- plus satu baris ber-bahan_bean_id NULL untuk produk tanpa slot bean.
create view public.v_harga_produk with (security_invoker = true) as
with slot as (
  select p.id as produk_id, p.nama as produk_nama,
         exists (
           select 1 from public.resep_baris rb
           where rb.resep_versi_id = public.resep_aktif(p.id) and rb.peran = 'bean'
         ) as pakai_bean
  from public.produk p
  where p.aktif
),
lot as (
  select b.id, b.nama
  from public.bahan b
  join public.v_stok_bahan v on v.id = b.id
  where b.jenis = 'bean' and b.aktif and v.stok > 0
)
select s.produk_id, s.produk_nama,
       l.id   as bahan_bean_id,
       l.nama as bean_nama,
       public.hitung_hpp(s.produk_id, l.id) as hpp,
       public.hitung_harga_jual(s.produk_id, public.hitung_hpp(s.produk_id, l.id)) as harga_jual
from slot s
join lot l on s.pakai_bean
union all
select s.produk_id, s.produk_nama,
       null::bigint, null::text,
       public.hitung_hpp(s.produk_id, null) as hpp,
       public.hitung_harga_jual(s.produk_id, public.hitung_hpp(s.produk_id, null)) as harga_jual
from slot s
where not s.pakai_bean;

-- Revoke dari PUBLIC saja TIDAK CUKUP di Supabase: api.auto_expose_new_tables
-- memberi EXECUTE/SELECT ke anon/authenticated/service_role secara INDIVIDUAL
-- lewat ALTER DEFAULT PRIVILEGES, bukan lewat pseudo-role PUBLIC -- jadi
-- revoke dari PUBLIC tidak menyentuh grant anon tersebut. Revoke dari anon di
-- bawah ini bukan duplikat dari baris revoke PUBLIC; keduanya menyasar target
-- yang berbeda dan sama-sama diperlukan, untuk fungsi maupun view.
revoke execute on function public.hitung_hpp(bigint, bigint, date)   from public;
revoke execute on function public.hitung_hpp(bigint, bigint, date)   from anon;
grant  execute on function public.hitung_hpp(bigint, bigint, date)   to authenticated;

revoke execute on function public.hitung_harga_jual(bigint, numeric) from public;
revoke execute on function public.hitung_harga_jual(bigint, numeric) from anon;
grant  execute on function public.hitung_harga_jual(bigint, numeric) to authenticated;

revoke select on public.v_harga_produk from public;
revoke select on public.v_harga_produk from anon;
grant  select on public.v_harga_produk to authenticated;
