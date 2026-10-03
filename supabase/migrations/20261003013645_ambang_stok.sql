-- Ambang stok menipis: batas bawah per bahan. Di bawah ini bahan muncul di
-- v_stok_menipis (peringatan). NULL = tidak dipantau. Satu-satunya tambahan
-- schema di tahap 2; tabel dan RPC lain sudah ada dari tahap 0b.
alter table public.bahan
  add column ambang_stok numeric(14,3) check (ambang_stok is null or ambang_stok >= 0);

comment on column public.bahan.ambang_stok is
  'Batas bawah stok. Di bawah ini bahan muncul di v_stok_menipis. NULL = tidak dipantau.';

-- security_invoker wajib (Global Constraint): stok yang dilihat pemakai sesuai
-- policy stok_gerakan_baca, bukan angka bocor. v_stok_bahan sudah demikian.
create view public.v_stok_menipis with (security_invoker = true) as
select b.id, b.nama, b.satuan, v.stok, b.ambang_stok
from public.bahan b
join public.v_stok_bahan v on v.id = b.id
where b.aktif and b.ambang_stok is not null and v.stok < b.ambang_stok;

-- Hardening (mengikuti pola lockdown 20260912154519 untuk view): default
-- privilege Supabase masih memberi authenticated arwdDxtm pada view baru,
-- jadi revoke-all dulu baru grant SELECT — plan asli hanya revoke anon.
revoke all on public.v_stok_menipis from anon;
revoke all on public.v_stok_menipis from authenticated;
grant  select on public.v_stok_menipis to authenticated;
