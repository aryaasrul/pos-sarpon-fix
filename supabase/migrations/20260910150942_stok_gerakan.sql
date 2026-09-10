create table public.stok_gerakan (
  id           bigint  generated always as identity primary key,
  bahan_id     bigint  not null references public.bahan(id) on delete restrict,
  jenis        text    not null check (jenis in
                 ('awal','beli','jual','opname','koreksi','waste','sample')),
  jumlah       numeric(14,3) not null check (jumlah <> 0),   -- + masuk, − keluar
  ref_tabel    text,
  ref_id       bigint,
  catatan      text,
  dicatat_oleh uuid    references public.pengguna(id) on delete restrict,
  terjadi_pada timestamptz not null default now(),

  constraint arah_sesuai_jenis check (
    (jenis in ('awal','beli')           and jumlah > 0) or
    (jenis in ('jual','waste','sample') and jumlah < 0) or
    (jenis in ('opname','koreksi'))
  )
);

create index stok_gerakan_bahan on public.stok_gerakan (bahan_id);
create index stok_gerakan_waktu on public.stok_gerakan (terjadi_pada desc);
create index stok_gerakan_ref   on public.stok_gerakan (ref_tabel, ref_id)
  where ref_tabel is not null;

-- Ledger bersifat append-only. Koreksi dilakukan dengan baris baru berjenis
-- 'koreksi', bukan dengan mengedit baris lama.
create function privat.tolak_ubah_ledger() returns trigger
language plpgsql security definer set search_path = privat, public, pg_temp as $$
begin
  raise exception 'Tabel % bersifat append-only. Gunakan baris koreksi, bukan % .',
    tg_table_name, tg_op using errcode = 'P0001';
end;
$$;

-- Fungsi ini hanya dipanggil oleh trigger, tidak pernah dipanggil langsung
-- oleh role manapun, sehingga tidak ada grant execute yang cocok untuk
-- diberikan -- trigger berjalan di bawah privilese pemilik tabel, bukan
-- privilese role yang menjalankan UPDATE/DELETE. Revoke saja, tanpa grant.
revoke execute on function privat.tolak_ubah_ledger() from public;

create trigger stok_gerakan_append_only
  before update or delete on public.stok_gerakan
  for each row execute function privat.tolak_ubah_ledger();

create view public.v_stok_bahan with (security_invoker = true) as
select b.id, b.nama, b.satuan, coalesce(sum(g.jumlah), 0) as stok
from public.bahan b
left join public.stok_gerakan g on g.bahan_id = b.id
where b.lacak_stok
group by b.id, b.nama, b.satuan;

alter table public.stok_gerakan enable row level security;

-- Sengaja TIDAK ada policy UPDATE maupun DELETE.
create policy stok_gerakan_baca on public.stok_gerakan
  for select to authenticated using ( true );

-- Kasir boleh mencatat opname/waste/sample; jenis lain hanya lewat RPC.
create policy stok_gerakan_catat_manual on public.stok_gerakan
  for insert to authenticated
  with check (
    privat.peran_saya() in ('owner','kasir')
    and jenis in ('opname','koreksi','waste','sample')
    and dicatat_oleh = (select auth.uid())
  );

grant select, insert on public.stok_gerakan to authenticated;
grant select on public.v_stok_bahan to authenticated;
