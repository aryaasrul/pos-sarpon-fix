-- Laporan: laba rugi (akrual), arus kas (kas), untung per lot, nilai susut.
-- Semua jawaban uang -> security definer owner-only (amandemen §1.6, pola
-- saldo_kas()): kasir ditolak 42501, bukan diberi angka parsial dari RLS shift.
create function public.nilai_susut(p_dari date, p_sampai date)
returns numeric
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(sum(
    abs(g.jumlah) * coalesce(public.harga_bahan(g.bahan_id, g.terjadi_pada::date), 0)
  ), 0)
  from public.stok_gerakan g
  where g.terjadi_pada::date between p_dari and p_sampai
    and (g.jenis in ('waste','sample') or (g.jenis = 'opname' and g.jumlah < 0))
$$;
revoke execute on function public.nilai_susut(date, date) from public;
revoke execute on function public.nilai_susut(date, date) from anon;
-- sengaja TIDAK di-grant ke authenticated: internal helper, dipanggil
-- laporan_laba_rugi (security definer, jalan sebagai postgres).

create function public.laporan_laba_rugi(p_dari date, p_sampai date)
returns table (
  pendapatan  numeric,
  hpp_terjual numeric,
  laba_kotor  numeric,
  beban       numeric,
  susut       numeric,
  laba_bersih numeric
)
language plpgsql stable security definer set search_path = public, privat, pg_temp as $$
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Laporan hanya untuk owner' using errcode = '42501';
  end if;
  return query
    with jual as (
      select coalesce(sum(ti.total), 0)               as pendapatan,
             coalesce(sum(ti.hpp_satuan * ti.qty), 0) as hpp
      from public.transaksi_item ti
      join public.transaksi t on t.id = ti.transaksi_id
      where t.dibatalkan_pada is null
        and t.terjadi_pada::date between p_dari and p_sampai
    ),
    bbn as (
      -- -sum(jumlah), BUKAN sum(abs(jumlah)): selisih_kas berarah dua arah,
      -- abs() akan salah menghitung kelebihan kas sebagai biaya.
      select -coalesce(sum(k.jumlah), 0) as beban
      from public.kas_gerakan k
      join public.kas_kategori kk on kk.kode = k.kategori_kode
      where kk.tipe_akun = 'beban'
        and k.terjadi_pada::date between p_dari and p_sampai
    ),
    sst as (
      select public.nilai_susut(p_dari, p_sampai) as susut
    )
    select j.pendapatan, j.hpp, j.pendapatan - j.hpp, b.beban, s.susut,
           j.pendapatan - j.hpp - b.beban - s.susut
    from jual j, bbn b, sst s;
end;
$$;
revoke execute on function public.laporan_laba_rugi(date, date) from public;
revoke execute on function public.laporan_laba_rugi(date, date) from anon;
grant  execute on function public.laporan_laba_rugi(date, date) to authenticated;

create function public.laporan_arus_kas(p_dari date, p_sampai date)
returns table (kode text, nama text, tipe_akun text, total numeric)
language plpgsql stable security definer set search_path = public, privat, pg_temp as $$
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Laporan hanya untuk owner' using errcode = '42501';
  end if;
  return query
    select kk.kode, kk.nama, kk.tipe_akun, sum(k.jumlah)
    from public.kas_gerakan k
    join public.kas_kategori kk on kk.kode = k.kategori_kode
    where k.terjadi_pada::date between p_dari and p_sampai
    group by kk.kode, kk.nama, kk.tipe_akun
    order by kk.tipe_akun, kk.nama;
end;
$$;
revoke execute on function public.laporan_arus_kas(date, date) from public;
revoke execute on function public.laporan_arus_kas(date, date) from anon;
grant  execute on function public.laporan_arus_kas(date, date) to authenticated;

-- Menggantikan view v_untung_per_lot (yang security_invoker + grant authenticated
-- -> bocor ke kasir). Satu lot = satu bahan dengan harga permanen.
create function public.untung_per_lot()
returns table (
  lot_id bigint, nama text, kelompok text,
  pendapatan numeric, hpp numeric, laba numeric,
  gelas numeric, susut_gram numeric
)
language plpgsql stable security definer set search_path = public, privat, pg_temp as $$
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Laporan hanya untuk owner' using errcode = '42501';
  end if;
  return query
    select b.id, b.nama, b.kelompok,
           coalesce(p.pendapatan, 0), coalesce(p.hpp, 0), coalesce(p.laba, 0),
           coalesce(p.gelas, 0), coalesce(s.susut_gram, 0)
    from public.bahan b
    left join lateral (
      select sum(ti.total)               as pendapatan,
             sum(ti.hpp_satuan * ti.qty) as hpp,
             sum(ti.laba)                as laba,
             sum(ti.qty)                 as gelas
      from public.transaksi_item ti
      join public.transaksi t on t.id = ti.transaksi_id
      where ti.bahan_bean_id = b.id and t.dibatalkan_pada is null
    ) p on true
    left join lateral (
      select sum(abs(g.jumlah)) as susut_gram
      from public.stok_gerakan g
      where g.bahan_id = b.id
        and (g.jenis in ('waste','sample') or (g.jenis = 'opname' and g.jumlah < 0))
    ) s on true
    where b.jenis = 'bean';
end;
$$;
revoke execute on function public.untung_per_lot() from public;
revoke execute on function public.untung_per_lot() from anon;
grant  execute on function public.untung_per_lot() to authenticated;
