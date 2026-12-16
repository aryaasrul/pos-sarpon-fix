-- Wadah kas + saldo awal dalam satu langkah
-- (spec docs/specs/2026-12-16-stok-awal-design.md §4.1). Saldo awal dicatat
-- sebagai kas_gerakan kategori 'saldo_awal' (ekuitas), jadi bukan pendapatan.

create function public.buat_wadah_kas(
  p_nama       text,
  p_jenis      text,
  p_saldo_awal numeric
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid uuid := (select auth.uid());
  v_id  bigint;
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh membuat wadah kas' using errcode = '42501';
  end if;
  if p_jenis is null or p_jenis not in ('tunai', 'bank', 'ewallet') then
    raise exception 'Jenis wadah tidak dikenal' using errcode = 'P0025';
  end if;
  if p_saldo_awal is null or p_saldo_awal < 0 then
    raise exception 'Saldo awal tidak boleh negatif' using errcode = 'P0004';
  end if;

  -- Nama ganda gagal di constraint unique kas_wadah (23505); service
  -- menerjemahkannya menjadi pesan yang bisa dibaca.
  insert into public.kas_wadah (nama, jenis) values (btrim(p_nama), p_jenis)
  returning id into v_id;

  if p_saldo_awal > 0 then
    insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, ref_tabel, ref_id,
                                    dicatat_oleh, shift_id, catatan)
    values (v_id, 'saldo_awal', p_saldo_awal, 'kas_wadah', v_id,
            v_uid, privat.shift_terbuka(), 'Saldo awal');
  end if;

  return v_id;
end;
$$;

revoke execute on function public.buat_wadah_kas(text, text, numeric) from public;
revoke execute on function public.buat_wadah_kas(text, text, numeric) from anon;
grant  execute on function public.buat_wadah_kas(text, text, numeric) to authenticated;
