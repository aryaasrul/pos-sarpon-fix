-- Buku di aplikasi baru (spec docs/specs/2026-10-24-buku-design.md).
-- Model D6: buku = bahan jenis 'barang' + produk harga_mode 'tetap' + resep satu baris.

alter table public.bahan
  add column penulis text,
  add column isbn    text,
  add constraint isbn_tidak_kosong check (isbn is null or length(btrim(isbn)) > 0);

-- ISBN unik hanya bila diisi; banyak buku tanpa ISBN boleh.
create unique index bahan_isbn_unik on public.bahan (isbn) where isbn is not null;

-- Satu baris per buku: produk -> resep aktif -> baris 'tetap' yang bahannya 'barang'.
create view public.v_buku with (security_invoker = true) as
select p.id                     as produk_id,
       b.id                     as bahan_id,
       b.nama                   as judul,
       b.penulis,
       b.isbn,
       public.harga_bahan(b.id) as harga_beli,
       p.harga_tetap            as harga_jual,
       coalesce(s.stok, 0)      as stok,
       (b.aktif and p.aktif)    as aktif
from public.produk p
join public.resep_baris rb on rb.resep_versi_id = public.resep_aktif(p.id) and rb.peran = 'tetap'
join public.bahan b        on b.id = rb.bahan_id and b.jenis = 'barang'
left join public.v_stok_bahan s on s.id = b.id
where p.harga_mode = 'tetap' and p.kategori = 'buku';

revoke all    on public.v_buku from anon;
revoke all    on public.v_buku from authenticated;
grant  select on public.v_buku to authenticated;

create function public.simpan_buku(
  p_judul      text,
  p_penulis    text,
  p_isbn       text,
  p_harga_beli numeric,
  p_harga_jual numeric,
  p_buku_id    bigint  default null,
  p_aktif      boolean default null
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid     uuid := (select auth.uid());
  v_judul   text := btrim(coalesce(p_judul, ''));
  v_penulis text := nullif(btrim(coalesce(p_penulis, '')), '');
  v_isbn    text := nullif(btrim(coalesce(p_isbn, '')), '');
  v_bahan   bigint;
  v_produk  bigint;
  v_versi   bigint;
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh mengelola buku' using errcode = '42501';
  end if;
  if v_judul = '' then
    raise exception 'Judul buku wajib diisi' using errcode = '22023';
  end if;
  if p_harga_jual is null or p_harga_jual < 0
     or p_harga_jual::text in ('NaN', 'Infinity', '-Infinity') then
    raise exception 'Harga jual tidak valid' using errcode = '22023';
  end if;
  if p_harga_beli is not null and (p_harga_beli < 0
     or p_harga_beli::text in ('NaN', 'Infinity', '-Infinity')) then
    raise exception 'Harga beli tidak valid' using errcode = '22023';
  end if;

  if p_buku_id is null then
    -- Buat: harga beli wajib, kalau tidak HPP kosong dan buku hilang dari papan.
    if p_harga_beli is null then
      raise exception 'Harga beli wajib diisi untuk buku baru' using errcode = '22023';
    end if;

    insert into public.bahan (nama, jenis, satuan, lacak_stok, aktif, penulis, isbn)
    values (v_judul, 'barang', 'pcs', true, coalesce(p_aktif, true), v_penulis, v_isbn)
    returning id into v_bahan;

    insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari, catatan)
    values (v_bahan, p_harga_beli, current_date, 'Harga beli awal');

    insert into public.produk (nama, kategori, aktif, harga_mode, harga_tetap)
    values (v_judul, 'buku', coalesce(p_aktif, true), 'tetap', p_harga_jual)
    returning id into v_produk;

    insert into public.resep_versi (produk_id, versi, berlaku_dari, catatan, dibuat_oleh)
    values (v_produk, 1, current_date, 'Buku', v_uid)
    returning id into v_versi;

    insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
    values (v_versi, 'tetap', v_bahan, 1);

    return v_bahan;
  end if;

  -- Ubah
  select b.id, p.id into v_bahan, v_produk
  from public.bahan b
  join public.resep_baris rb on rb.bahan_id = b.id and rb.peran = 'tetap'
  join public.resep_versi rv on rv.id = rb.resep_versi_id
  join public.produk p       on p.id = rv.produk_id
                             and p.harga_mode = 'tetap' and p.kategori = 'buku'
  where b.id = p_buku_id and b.jenis = 'barang'
    and rb.resep_versi_id = public.resep_aktif(p.id)
  order by p.id
  limit 1;
  if v_bahan is null then
    raise exception 'Buku tidak ditemukan' using errcode = 'P0020';
  end if;

  update public.bahan
     set nama = v_judul, penulis = v_penulis, isbn = v_isbn, aktif = coalesce(p_aktif, aktif)
   where id = v_bahan;
  update public.produk
     set nama = v_judul, harga_tetap = p_harga_jual, aktif = coalesce(p_aktif, aktif)
   where id = v_produk;

  if p_harga_beli is not null then
    insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari, catatan)
    values (v_bahan, p_harga_beli, current_date, 'Harga beli diubah')
    on conflict (bahan_id, berlaku_dari)
      do update set harga_satuan = excluded.harga_satuan, catatan = excluded.catatan;
  end if;

  return v_bahan;
end;
$$;

revoke execute on function public.simpan_buku(text,text,text,numeric,numeric,bigint,boolean) from public;
revoke execute on function public.simpan_buku(text,text,text,numeric,numeric,bigint,boolean) from anon;
grant  execute on function public.simpan_buku(text,text,text,numeric,numeric,bigint,boolean) to authenticated;
