-- RPC saldo_kas() — satu-satunya cara sah bagi UI membaca saldo kas per wadah.
--
-- View v_saldo_kas tidak boleh dipakai UI: ia wajib security_invoker (Global
-- Constraint), jadi sum()-nya berjalan di bawah policy pembaca. Untuk kasir,
-- policy kas_gerakan_baca mempersempit ke shift sendiri yang terbuka, sehingga
-- view TETAP mengembalikan satu baris dengan saldo yang SALAH (terbukti:
-- saldo 1.000.000, kasir melihat 0). Angka uang yang dikarang lebih berbahaya
-- daripada penolakan, maka SELECT-nya dicabut dari authenticated di
-- 20260912154519_kunci_hak_akses.sql. Lihat amandemen §1.6.
--
-- Jawaban soal uang wajib lewat RPC SECURITY DEFINER seperti semua yang lain.
-- tutup_kasir_harian() tidak terpengaruh: ia sudah SECURITY DEFINER dan membaca
-- view sebagai pemilik. saldo_kas() ini untuk kebutuhan baca UI (halaman /kas).
--
-- Akses owner-only (keputusan pemilik K-SALDO, 2026-10-01): kasir tidak
-- melihat laba/modal. Halaman /kas/tutup untuk kasir tidak memanggil RPC ini —
-- kasir masukkan hasil hitung, tutup_kasir_harian() balas dengan selisih; baris
-- tutup_kasir milik sendiri (termasuk saldo_sistem) terbaca lewat policy
-- tutup_kasir_baca.
create function public.saldo_kas()
returns table (id bigint, nama text, jenis text, saldo numeric(14,2))
language plpgsql security definer set search_path = public, privat, pg_temp as $$
begin
  -- privat.peran_saya() NULL untuk pemanggil tanpa baris pengguna aktif, dan
  -- `NULL <> 'owner'` bernilai NULL (bukan true) -> raise tidak menyala ->
  -- pemanggil tak dikenal lolos. `is distinct from` memperlakukan NULL sebagai
  -- "bukan owner" yang tegas (amandemen §1.4).
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh melihat saldo kas' using errcode = '42501';
  end if;

  return query
    select w.id, w.nama, w.jenis, coalesce(sum(g.jumlah), 0)
    from public.kas_wadah w
    left join public.kas_gerakan g on g.wadah_id = w.id
    group by w.id, w.nama, w.jenis
    order by w.id;
end;
$$;

-- Revoke dari PUBLIC saja TIDAK CUKUP di Supabase: ALTER DEFAULT PRIVILEGES
-- memberi EXECUTE ke anon/authenticated/service_role secara INDIVIDUAL, bukan
-- lewat pseudo-role PUBLIC (amandemen §1.2). Tiga statement wajib.
revoke execute on function public.saldo_kas() from public;
revoke execute on function public.saldo_kas() from anon;
grant  execute on function public.saldo_kas() to authenticated;
