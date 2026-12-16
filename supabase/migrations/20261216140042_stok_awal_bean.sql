-- Stok awal lot bean (spec docs/specs/2026-12-16-stok-awal-design.md §4.1).
-- Untuk bean yang SUDAH ada di rak saat peralihan: lot + harga + stok jenis
-- 'awal', TANPA kas_gerakan. Bean yang baru dibeli tetap lewat
-- catat_pembelian_bean(), yang mencatat uang keluar.

create function public.catat_stok_awal_bean(
  p_nama           text,
  p_roaster        text,
  p_proses         text,
  p_tgl_roast      date,
  p_kelompok       text,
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
  -- Harga 0 diam-diam membuat HPP kopi terlalu murah; lot gratis tetap diisi
  -- harga pasarnya.
  if p_harga_per_gram is null or p_harga_per_gram <= 0 then
    raise exception 'Harga per gram harus lebih dari nol' using errcode = 'P0021';
  end if;

  insert into public.bahan (nama, jenis, satuan, lacak_stok, kelompok,
                            roaster, proses, tgl_roast, tgl_terima)
  values (btrim(p_nama), 'bean', 'gram', true, nullif(btrim(p_kelompok), ''),
          nullif(btrim(p_roaster), ''), nullif(btrim(p_proses), ''), p_tgl_roast, current_date)
  returning id into v_lot;

  insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari, catatan)
  values (v_lot, p_harga_per_gram, current_date, 'Stok awal');

  -- jenis 'awal' mewajibkan jumlah positif (arah_sesuai_jenis).
  insert into public.stok_gerakan (bahan_id, jenis, jumlah, ref_tabel, ref_id, catatan, dicatat_oleh)
  values (v_lot, 'awal', p_gram, 'bahan', v_lot, 'Stok awal', v_uid);

  return v_lot;
end;
$$;

-- Revoke dari anon wajib terpisah dari PUBLIC (lihat rpc_pembelian_bean).
revoke execute on function
  public.catat_stok_awal_bean(text, text, text, date, text, numeric, numeric) from public;
revoke execute on function
  public.catat_stok_awal_bean(text, text, text, date, text, numeric, numeric) from anon;
grant execute on function
  public.catat_stok_awal_bean(text, text, text, date, text, numeric, numeric) to authenticated;
