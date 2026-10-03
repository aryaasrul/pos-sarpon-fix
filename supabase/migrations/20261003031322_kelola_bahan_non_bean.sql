-- Master bahan dan harga disimpan atomik. RLS owner tetap berlaku.
create function public.simpan_bahan_non_bean(
  p_nama text, p_satuan text, p_jumlah_kemasan numeric,
  p_harga_total numeric, p_berlaku_dari date, p_bahan_id bigint default null
) returns bigint language plpgsql security invoker set search_path = public, pg_temp as $$
declare v_id bigint; v_satuan text;
begin
  if not exists(select 1 from public.pengguna where id = auth.uid() and peran = 'owner' and aktif) then
    raise exception 'Hanya owner yang boleh mengelola bahan' using errcode = '42501';
  end if;
  if p_nama is null or length(btrim(p_nama)) = 0 or p_satuan is null or p_satuan not in ('gram', 'ml', 'pcs') then
    raise exception 'Nama dan satuan bahan wajib diisi';
  end if;
  if p_bahan_id is null and p_harga_total is null then
    raise exception 'Harga bahan baru wajib diisi';
  end if;
  if p_harga_total is not null and (p_harga_total < 0 or p_harga_total::text in ('NaN','Infinity','-Infinity') or
    p_jumlah_kemasan is null or p_jumlah_kemasan <= 0 or p_jumlah_kemasan::text in ('NaN','Infinity','-Infinity') or p_berlaku_dari is null) then
    raise exception 'Harga, ukuran kemasan, dan tanggal berlaku tidak valid';
  end if;
  if p_bahan_id is null then
    insert into public.bahan(nama, jenis, satuan, lacak_stok)
    values (btrim(p_nama), 'non_bean', p_satuan, false) returning id into v_id;
  else
    select id, satuan into v_id, v_satuan from public.bahan
    where id = p_bahan_id and jenis = 'non_bean' and aktif for update;
    if v_id is null then raise exception 'Bahan non-bean tidak ditemukan'; end if;
    if v_satuan <> p_satuan then raise exception 'Satuan bahan yang sudah dibuat tidak dapat diubah'; end if;
    update public.bahan set nama = btrim(p_nama) where id = v_id;
  end if;
  if p_harga_total is not null then
    if exists(select 1 from public.bahan_harga where bahan_id = v_id and berlaku_dari = p_berlaku_dari) then
      raise exception 'Harga pada tanggal ini sudah ada. Pilih tanggal berlaku baru; harga lama tetap tersimpan.';
    end if;
    insert into public.bahan_harga(bahan_id, harga_satuan, berlaku_dari, catatan)
    values(v_id, p_harga_total / p_jumlah_kemasan, p_berlaku_dari, 'Harga kemasan ' || p_jumlah_kemasan || ' ' || p_satuan || ': Rp ' || p_harga_total);
  end if;
  return v_id;
end;
$$;
revoke execute on function public.simpan_bahan_non_bean(text,text,numeric,numeric,date,bigint) from public, anon;
grant execute on function public.simpan_bahan_non_bean(text,text,numeric,numeric,date,bigint) to authenticated;

-- Lebih dari satu revisi sehari harus membuat versi baru, bukan menimpa resep.
alter table public.resep_versi drop constraint resep_versi_produk_id_berlaku_dari_key;
create or replace function public.resep_aktif(p_produk_id bigint, p_tanggal date default current_date)
returns bigint language sql stable security invoker set search_path = public, pg_temp as $$
  select id from public.resep_versi where produk_id = p_produk_id and berlaku_dari <= p_tanggal
  order by berlaku_dari desc, versi desc limit 1
$$;

create function public.simpan_resep_baru(p_produk_id bigint, p_baris jsonb, p_catatan text default null)
returns bigint language plpgsql security invoker set search_path = public, pg_temp as $$
declare v_id bigint; v_versi integer; v_baris jsonb;
begin
  if not exists(select 1 from public.pengguna where id = auth.uid() and peran = 'owner' and aktif) then raise exception 'Hanya owner yang boleh mengubah resep' using errcode = '42501'; end if;
  perform 1 from public.produk where id = p_produk_id for update;
  if not found then raise exception 'Produk tidak ditemukan'; end if;
  if jsonb_typeof(p_baris) is distinct from 'array' then raise exception 'Isi resep tidak valid'; end if;
  if jsonb_array_length(p_baris) = 0 then raise exception 'Resep tidak boleh kosong'; end if;
  for v_baris in select value from jsonb_array_elements(p_baris) loop
    if (v_baris->>'peran') is null or (v_baris->>'peran') not in ('bean','tetap') or
       (v_baris->>'jumlah') is null or (v_baris->>'jumlah')::numeric <= 0 or
       (v_baris->>'jumlah')::numeric::text in ('NaN','Infinity','-Infinity') then
      raise exception 'Peran dan takaran resep tidak valid';
    end if;
    if v_baris->>'peran' = 'tetap' and not exists(
      select 1 from public.bahan where id = (v_baris->>'bahan_id')::bigint and jenis <> 'bean' and aktif
    ) then raise exception 'Bahan resep tidak tersedia'; end if;
  end loop;
  select coalesce(max(versi),0) + 1 into v_versi from public.resep_versi where produk_id = p_produk_id;
  insert into public.resep_versi(produk_id, versi, berlaku_dari, catatan, dibuat_oleh)
  values(p_produk_id, v_versi, (now() at time zone 'Asia/Jakarta')::date, p_catatan, auth.uid()) returning id into v_id;
  insert into public.resep_baris(resep_versi_id, peran, bahan_id, jumlah)
  select v_id, b->>'peran', case when b->>'peran' = 'bean' then null else (b->>'bahan_id')::bigint end,
         (b->>'jumlah')::numeric from jsonb_array_elements(p_baris) b;
  return v_id;
end;
$$;
revoke execute on function public.simpan_resep_baru(bigint,jsonb,text) from public, anon;
grant execute on function public.simpan_resep_baru(bigint,jsonb,text) to authenticated;
