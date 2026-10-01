-- K-3.1 (amandemen §3.1): tanggal tutup kasir diambil dari server dalam WIB,
-- bukan diterima dari client.
--
-- DB jalan di UTC, toko di WIB (UTC+7). Sebelumnya tutup_kasir_harian
-- membandingkan p_tanggal (dari client) dengan current_date server (UTC),
-- jadi tutup kasir antara 00:00-07:00 WIB membawa tanggal client satu hari
-- di depan UTC current_date dan ditolak P0017 mentah-mentah. Warung kopi
-- tutup buku lewat tengah malam itu biasa.
--
-- Keputusan pemilik (2026-10-01): "ambil tanggal dari server, jangan terima
-- dari client." Maka p_tanggal DICABUT dari signature -- tanggal dihitung
-- server-side sebagai (now() AT TIME ZONE 'Asia/Jakarta')::date. Backdate
-- jadi mustahil secara struktural (tidak ada input tanggal), sehingga penjaga
-- P0017 pensiun. P0017 tidak terpakai lagi di function manapun.
--
-- create or replace TIDAK bisa mengubah daftar argumen (membuat overload baru,
-- meninggalkan yang lama), jadi drop + create. Drop menghapus grant; tiga
-- statement revoke/grant dipasang ulang (amandemen §1.2).

drop function public.tutup_kasir_harian(date, bigint, numeric, text);

create function public.tutup_kasir_harian(
  p_wadah_id    bigint,
  p_saldo_fisik numeric,
  p_catatan     text default null
) returns numeric
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid     uuid := (select auth.uid());
  v_tanggal date := (now() at time zone 'Asia/Jakarta')::date;
  v_sistem  numeric;
  v_selisih numeric;
  v_tutup   bigint;
begin
  if privat.peran_saya() is null then
    raise exception 'Harus login' using errcode = '42501';
  end if;

  select saldo into v_sistem from public.v_saldo_kas where id = p_wadah_id;
  if v_sistem is null then
    raise exception 'Wadah % tidak ditemukan', p_wadah_id using errcode = 'P0010';
  end if;

  v_selisih := p_saldo_fisik - v_sistem;

  insert into public.tutup_kasir (tanggal, wadah_id, saldo_sistem, saldo_fisik,
                                  catatan, ditutup_oleh)
  values (v_tanggal, p_wadah_id, v_sistem, p_saldo_fisik, p_catatan, v_uid)
  returning id into v_tutup;

  if v_selisih <> 0 then
    insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, ref_tabel,
                                    ref_id, catatan, dicatat_oleh, shift_id)
    values (p_wadah_id, 'selisih_kas', v_selisih, 'tutup_kasir', v_tutup,
            coalesce(p_catatan, 'Selisih tutup kasir'), v_uid, privat.shift_terbuka());
  end if;

  return v_selisih;
end;
$$;

revoke execute on function public.tutup_kasir_harian(bigint, numeric, text) from public;
revoke execute on function public.tutup_kasir_harian(bigint, numeric, text) from anon;
grant  execute on function public.tutup_kasir_harian(bigint, numeric, text) to authenticated;
