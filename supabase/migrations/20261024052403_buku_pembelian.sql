-- Idempotensi pembelian buku: kunci disimpan di baris stok_gerakan jenis 'beli'
-- (satu baris per pembelian), pola yang sama dengan transaksi.client_request_id.
-- Kolom nullable baru; trigger append-only dan hak akses tidak berubah.
alter table public.stok_gerakan add column client_request_id uuid unique;

create function public.catat_pembelian_buku(
  p_buku_id           bigint,
  p_jumlah            integer,
  p_harga_total       numeric,
  p_wadah_id          bigint,
  p_client_request_id uuid
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid    uuid   := (select auth.uid());
  v_shift  bigint := privat.shift_terbuka();
  v_judul  text;
  v_gerak  bigint;
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh mencatat pembelian' using errcode = '42501';
  end if;
  if p_client_request_id is null then
    raise exception 'Kunci pembelian wajib diisi' using errcode = '22023';
  end if;

  -- Ulangan dari request yang sama mengembalikan hasil lama tanpa menulis apa pun.
  select id into v_gerak from public.stok_gerakan
   where client_request_id = p_client_request_id and jenis = 'beli';
  if found then
    return v_gerak;
  end if;

  if p_jumlah is null or p_jumlah <= 0 then
    raise exception 'Jumlah harus lebih dari nol' using errcode = 'P0004';
  end if;
  if p_harga_total is null or p_harga_total <= 0
     or p_harga_total::text in ('NaN', 'Infinity', '-Infinity') then
    raise exception 'Total harga harus lebih dari nol' using errcode = 'P0004';
  end if;

  select judul into v_judul from public.v_buku
   where bahan_id = p_buku_id and aktif;
  if v_judul is null then
    raise exception 'Buku tidak ditemukan' using errcode = 'P0020';
  end if;

  insert into public.stok_gerakan
    (bahan_id, jenis, jumlah, ref_tabel, ref_id, dicatat_oleh, client_request_id)
  values (p_buku_id, 'beli', p_jumlah, 'bahan', p_buku_id, v_uid, p_client_request_id)
  returning id into v_gerak;

  insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari, catatan)
  values (p_buku_id, p_harga_total / p_jumlah, current_date,
          format('Pembelian %s eksemplar seharga %s', p_jumlah, p_harga_total))
  on conflict (bahan_id, berlaku_dari)
    do update set harga_satuan = excluded.harga_satuan, catatan = excluded.catatan;

  insert into public.kas_gerakan
    (wadah_id, kategori_kode, jumlah, ref_tabel, ref_id, dicatat_oleh, shift_id, catatan)
  values (p_wadah_id, 'belanja_bahan', -p_harga_total, 'bahan', p_buku_id, v_uid, v_shift,
          format('Beli buku %s', v_judul));

  return v_gerak;
end;
$$;

revoke execute on function public.catat_pembelian_buku(bigint,integer,numeric,bigint,uuid) from public;
revoke execute on function public.catat_pembelian_buku(bigint,integer,numeric,bigint,uuid) from anon;
grant  execute on function public.catat_pembelian_buku(bigint,integer,numeric,bigint,uuid) to authenticated;
