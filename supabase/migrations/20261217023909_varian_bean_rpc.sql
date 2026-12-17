-- RPC varian bean, daftar bean per menu, ubah lot, dan lot baru yang memilih varian
-- (spec docs/specs/2026-12-17-varian-bean-design.md §4.3). Semua owner saja.

-- Varian untuk lot baru / baris menu baru harus ada dan aktif.
create function privat.wajib_varian_aktif(p_varian_id bigint) returns void
language plpgsql stable set search_path = public, privat, pg_temp as $$
begin
  if p_varian_id is null or not exists (
    select 1 from public.bean_varian where id = p_varian_id and aktif
  ) then
    raise exception 'Varian bean tidak ditemukan atau sudah nonaktif' using errcode = 'P0027';
  end if;
end;
$$;
revoke execute on function privat.wajib_varian_aktif(bigint) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- simpan_varian_bean: p_id null = varian baru. Nama ganda dibiarkan naik sebagai
-- 23505 (indeks unik lower(btrim(nama))); service menerjemahkannya.
-- ---------------------------------------------------------------------------
create function public.simpan_varian_bean(p_id bigint, p_nama text, p_jenis text, p_aktif boolean)
returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_id bigint;
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh mengelola varian bean' using errcode = '42501';
  end if;
  if p_jenis is null or p_jenis not in ('espresso', 'filter', 'lainnya') then
    raise exception 'Jenis varian harus espresso, filter, atau lainnya' using errcode = 'P0030';
  end if;

  if p_id is null then
    insert into public.bean_varian (nama, jenis, aktif)
    values (btrim(p_nama), p_jenis, coalesce(p_aktif, true))
    returning id into v_id;
  else
    update public.bean_varian
    set nama = btrim(p_nama), jenis = p_jenis, aktif = coalesce(p_aktif, aktif)
    where id = p_id
    returning id into v_id;
    if v_id is null then
      raise exception 'Varian bean tidak ditemukan' using errcode = 'P0027';
    end if;
  end if;
  return v_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- atur_menu_bean: ganti seluruh daftar bean satu menu sekaligus.
-- p_baris = [{varian_id, gram}]; array kosong mengosongkan daftar.
-- ---------------------------------------------------------------------------
create function public.atur_menu_bean(p_produk_id bigint, p_baris jsonb)
returns integer
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_el      jsonb;
  v_varian  bigint;
  v_gram    numeric;
  v_dilihat bigint[] := '{}';
  v_jumlah  integer := 0;
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh mengatur daftar bean menu' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.resep_baris rb
    where rb.resep_versi_id = public.resep_aktif(p_produk_id) and rb.peran = 'bean'
  ) then
    raise exception 'Menu ini tidak memakai bean di resep aktifnya' using errcode = 'P0028';
  end if;
  if p_baris is null or jsonb_typeof(p_baris) <> 'array' then
    raise exception 'Daftar bean harus berupa array' using errcode = 'P0029';
  end if;

  -- Validasi seluruh daftar dulu: gagal satu, daftar lama utuh.
  for v_el in select * from jsonb_array_elements(p_baris) loop
    if jsonb_typeof(v_el) <> 'object'
       or jsonb_typeof(v_el -> 'varian_id') is distinct from 'number'
       or jsonb_typeof(v_el -> 'gram') is distinct from 'number' then
      raise exception 'Baris daftar bean tidak valid: %', v_el using errcode = 'P0029';
    end if;
    v_varian := (v_el ->> 'varian_id')::bigint;
    v_gram   := (v_el ->> 'gram')::numeric;
    if v_gram <= 0 then
      raise exception 'Takaran bean harus lebih dari nol' using errcode = 'P0029';
    end if;
    if v_varian = any (v_dilihat) then
      raise exception 'Varian bean muncul dua kali di daftar' using errcode = 'P0029';
    end if;
    v_dilihat := v_dilihat || v_varian;
    -- Varian nonaktif hanya boleh tetap kalau sudah terdaftar sebelumnya.
    if not exists (select 1 from public.menu_bean where produk_id = p_produk_id and varian_id = v_varian) then
      perform privat.wajib_varian_aktif(v_varian);
    end if;
  end loop;

  delete from public.menu_bean where produk_id = p_produk_id;
  insert into public.menu_bean (produk_id, varian_id, gram)
  select p_produk_id, (e ->> 'varian_id')::bigint, (e ->> 'gram')::numeric
  from jsonb_array_elements(p_baris) e;
  get diagnostics v_jumlah = row_count;
  return v_jumlah;
end;
$$;

-- ---------------------------------------------------------------------------
-- ubah_lot_bean: data lot dan harga per gram. Harga yang berbeda dari harga
-- berlaku ditulis berlaku hari ini (harga tanggal lalu tidak tersentuh); bila
-- hari ini sudah ada baris harga (mis. lot dibeli hari ini) barisnya diperbarui.
-- Stok tidak diubah di sini (pakai opname).
-- ---------------------------------------------------------------------------
create function public.ubah_lot_bean(
  p_lot_id         bigint,
  p_nama           text,
  p_varian_id      bigint,
  p_roaster        text,
  p_proses         text,
  p_tgl_roast      date,
  p_harga_per_gram numeric,
  p_aktif          boolean
) returns void
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_lot public.bahan%rowtype;
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh mengubah lot bean' using errcode = '42501';
  end if;
  select * into v_lot from public.bahan where id = p_lot_id for update;
  if not found or v_lot.jenis <> 'bean' then
    raise exception 'Lot bean tidak ditemukan' using errcode = 'P0031';
  end if;
  if p_varian_id is distinct from v_lot.varian_id then
    perform privat.wajib_varian_aktif(p_varian_id);
  end if;
  if p_harga_per_gram is null or p_harga_per_gram <= 0 then
    raise exception 'Harga per gram harus lebih dari nol' using errcode = 'P0021';
  end if;

  update public.bahan
  set nama      = btrim(p_nama),
      varian_id = p_varian_id,
      roaster   = nullif(btrim(p_roaster), ''),
      proses    = nullif(btrim(p_proses), ''),
      tgl_roast = p_tgl_roast,
      aktif     = coalesce(p_aktif, aktif)
  where id = p_lot_id;

  if public.harga_bahan(p_lot_id) is distinct from p_harga_per_gram then
    insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari, catatan)
    values (p_lot_id, p_harga_per_gram, current_date, 'Ubah lot')
    on conflict (bahan_id, berlaku_dari)
    do update set harga_satuan = excluded.harga_satuan, catatan = excluded.catatan;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Lot baru memilih varian (menggantikan teks bebas p_kelompok). Parameter
-- berubah tipe, jadi fungsi lama dihapus dan dibuat ulang.
-- ---------------------------------------------------------------------------
drop function public.catat_pembelian_bean(text, text, text, date, numeric, numeric, bigint, text);
drop function public.catat_stok_awal_bean(text, text, text, date, text, numeric, numeric);

create function public.catat_pembelian_bean(
  p_nama        text,
  p_roaster     text,
  p_proses      text,
  p_tgl_roast   date,
  p_gram        numeric,
  p_harga_total numeric,
  p_wadah_id    bigint,
  p_varian_id   bigint
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid   uuid := (select auth.uid());
  v_lot   bigint;
  v_shift bigint := privat.shift_terbuka();
begin
  -- `is distinct from`: peran NULL (tanpa auth.uid()) juga ditolak.
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh mencatat pembelian' using errcode = '42501';
  end if;
  if p_gram <= 0 then
    raise exception 'Gram harus lebih dari nol' using errcode = 'P0004';
  end if;
  perform privat.wajib_varian_aktif(p_varian_id);

  -- Satu pembelian = satu lot baru.
  insert into public.bahan (nama, jenis, satuan, lacak_stok, varian_id,
                            roaster, proses, tgl_roast, tgl_terima)
  values (p_nama, 'bean', 'gram', true, p_varian_id,
          p_roaster, p_proses, p_tgl_roast, current_date)
  returning id into v_lot;

  insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari, catatan)
  values (v_lot, p_harga_total / p_gram, current_date,
          format('Pembelian %s gram seharga %s', p_gram, p_harga_total));

  insert into public.stok_gerakan (bahan_id, jenis, jumlah, ref_tabel, ref_id, dicatat_oleh)
  values (v_lot, 'beli', p_gram, 'bahan', v_lot, v_uid);

  -- Pembelian stok = persediaan, bukan beban.
  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, ref_tabel, ref_id,
                                  dicatat_oleh, shift_id, catatan)
  values (p_wadah_id, 'belanja_bahan', -p_harga_total, 'bahan', v_lot, v_uid, v_shift,
          format('Beli %s', p_nama));

  return v_lot;
end;
$$;

create function public.catat_stok_awal_bean(
  p_nama           text,
  p_roaster        text,
  p_proses         text,
  p_tgl_roast      date,
  p_varian_id      bigint,
  p_gram           numeric,
  p_harga_per_gram numeric
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid uuid := (select auth.uid());
  v_lot bigint;
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh mencatat stok awal' using errcode = '42501';
  end if;
  if p_gram is null or p_gram <= 0 then
    raise exception 'Gram harus lebih dari nol' using errcode = 'P0004';
  end if;
  if p_harga_per_gram is null or p_harga_per_gram <= 0 then
    raise exception 'Harga per gram harus lebih dari nol' using errcode = 'P0021';
  end if;
  perform privat.wajib_varian_aktif(p_varian_id);

  insert into public.bahan (nama, jenis, satuan, lacak_stok, varian_id,
                            roaster, proses, tgl_roast, tgl_terima)
  values (btrim(p_nama), 'bean', 'gram', true, p_varian_id,
          nullif(btrim(p_roaster), ''), nullif(btrim(p_proses), ''), p_tgl_roast, current_date)
  returning id into v_lot;

  insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari, catatan)
  values (v_lot, p_harga_per_gram, current_date, 'Stok awal');

  -- Stok awal tidak menulis kas.
  insert into public.stok_gerakan (bahan_id, jenis, jumlah, ref_tabel, ref_id, catatan, dicatat_oleh)
  values (v_lot, 'awal', p_gram, 'bahan', v_lot, 'Stok awal', v_uid);

  return v_lot;
end;
$$;

-- Revoke dari anon wajib terpisah dari PUBLIC (lihat 20260912033336_rpc_pembelian_bean).
revoke execute on function
  public.simpan_varian_bean(bigint, text, text, boolean),
  public.atur_menu_bean(bigint, jsonb),
  public.ubah_lot_bean(bigint, text, bigint, text, text, date, numeric, boolean),
  public.catat_pembelian_bean(text, text, text, date, numeric, numeric, bigint, bigint),
  public.catat_stok_awal_bean(text, text, text, date, bigint, numeric, numeric)
from public, anon;
grant execute on function
  public.simpan_varian_bean(bigint, text, text, boolean),
  public.atur_menu_bean(bigint, jsonb),
  public.ubah_lot_bean(bigint, text, bigint, text, text, date, numeric, boolean),
  public.catat_pembelian_bean(text, text, text, date, numeric, numeric, bigint, bigint),
  public.catat_stok_awal_bean(text, text, text, date, bigint, numeric, numeric)
to authenticated;
