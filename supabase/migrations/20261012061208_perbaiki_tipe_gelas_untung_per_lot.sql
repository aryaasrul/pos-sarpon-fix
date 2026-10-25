-- SUM(integer) menghasilkan bigint, sedangkan kontrak RPC mengembalikan numeric.
-- Pertahankan signature, guard owner, dan grant; ubah tipe agregat secara eksplisit.
create or replace function public.untung_per_lot()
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
             sum(ti.qty)::numeric        as gelas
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
revoke execute on function public.untung_per_lot() from public, anon;
grant execute on function public.untung_per_lot() to authenticated;
