-- Tiga RPC untuk uang bergerak di luar penjualan: catat_kas() mencatat satu
-- gerakan kas biasa terhadap kategori (sewa, listrik, modal, prive, dll.),
-- transfer_kas() memindahkan kas antar wadah (laci -> bank), dan
-- tutup_kasir_harian() menutup kasir harian dengan membandingkan hasil
-- hitung fisik terhadap saldo ledger.
--
-- kas_gerakan bersifat append-only, sama seperti stok_gerakan (lihat trigger
-- kas_gerakan_append_only di 20260910152149_kas.sql): tidak satu pun RPC di
-- sini pernah UPDATE baris kas_gerakan yang sudah ada. tutup_kasir_harian()
-- khususnya TIDAK PERNAH mengubah saldo -- selisih antara fisik dan sistem
-- ditulis sebagai baris koreksi baru berkategori selisih_kas, persis seperti
-- catat_opname() menulis koreksi stok.

-- Pencatatan kas biasa: sewa, listrik, modal, prive, dll.
--
-- Kebijakan errcode P00xx lintas migration: kode BOLEH dipakai bersama kalau
-- artinya SAMA di semua function (mis. P0004 = "argumen kuantitas harus
-- positif", dipakai identik di rpc_pembelian_bean, rpc_stok_manual, dan di
-- sini) -- tapi WAJIB unik kalau artinya beda. P0007 dan P0008 di bawah ini
-- awalnya bentrok dengan arti lain di 20260912035600_rpc_stok_manual.sql
-- (P0007 = fisik opname negatif, P0008 = bahan tidak ditemukan) sehingga
-- direnumber ke P0011/P0012 -- pengecekan berikutnya yang menambah kode baru
-- WAJIB memeriksa migration lain dulu, bukan sekadar mengambil angka
-- berikutnya yang "kelihatan" belum dipakai di file ini.
create function public.catat_kas(
  p_wadah_id bigint,
  p_kategori text,
  p_jumlah   numeric,
  p_catatan  text default null
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid  uuid := (select auth.uid());
  v_arah text;
  v_id   bigint;
begin
  -- privat.peran_saya() bernilai NULL (bukan false) untuk pemanggil tanpa
  -- baris pengguna aktif, dan `NULL <> 'owner'` juga NULL -- bukan true --
  -- jadi `<>` biasa akan meloloskan pemanggil yang tidak dikenal begitu saja.
  -- `is distinct from` memperlakukan NULL sebagai "bukan owner" yang tegas.
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh mencatat kas' using errcode = '42501';
  end if;

  select arah into v_arah from public.kas_kategori where kode = p_kategori;
  if v_arah is null then
    raise exception 'Kategori % tidak dikenal', p_kategori using errcode = 'P0011';
  end if;
  if p_kategori = 'transfer' then
    raise exception 'Transfer harus lewat transfer_kas()' using errcode = 'P0012';
  end if;
  if p_jumlah <= 0 then
    raise exception 'Jumlah harus positif; arah ditentukan kategori'
      using errcode = 'P0004';
  end if;

  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, catatan,
                                  dicatat_oleh, shift_id)
  values (p_wadah_id, p_kategori,
          case when v_arah = 'keluar' then -p_jumlah else p_jumlah end,
          p_catatan, v_uid, privat.shift_terbuka())
  returning id into v_id;

  return v_id;
end;
$$;

-- Transfer selalu dua baris berpasangan, jumlah berlawanan, total nol.
-- pasangan_id hanya bisa ditulis pada baris KEDUA (masuk), yang menunjuk ke
-- baris pertama (keluar) yang sudah punya id -- baris pertama tidak pernah
-- di-UPDATE untuk balas menunjuk baliknya, karena itu berarti mengubah baris
-- ledger yang sudah ditulis. Pasangan sebuah baris dicari lewat
-- `pasangan_id = id or id = pasangan_id`, bukan lewat kolom yang simetris.
create function public.transfer_kas(
  p_dari    bigint,
  p_ke      bigint,
  p_jumlah  numeric,
  p_catatan text default null
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid   uuid := (select auth.uid());
  v_shift bigint := privat.shift_terbuka();
  v_keluar bigint;
  v_masuk  bigint;
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh memindahkan kas' using errcode = '42501';
  end if;
  if p_dari = p_ke then
    raise exception 'Wadah asal dan tujuan tidak boleh sama' using errcode = 'P0009';
  end if;
  if p_jumlah <= 0 then
    raise exception 'Jumlah harus positif' using errcode = 'P0004';
  end if;

  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, catatan,
                                  dicatat_oleh, shift_id)
  values (p_dari, 'transfer', -p_jumlah, p_catatan, v_uid, v_shift)
  returning id into v_keluar;

  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, catatan,
                                  dicatat_oleh, shift_id, pasangan_id)
  values (p_ke, 'transfer', p_jumlah, p_catatan, v_uid, v_shift, v_keluar)
  returning id into v_masuk;

  return v_masuk;
end;
$$;

-- Setelah tutup, saldo sistem SELALU sama dengan hasil hitung fisik.
-- Selisihnya tidak lenyap: tercatat sebagai kas_gerakan berkategori
-- selisih_kas. Sama seperti catat_opname(), jika fisik == sistem (selisih
-- nol) baris kas_gerakan TIDAK dicoba ditulis -- check (jumlah <> 0)
-- melarangnya -- tapi baris tutup_kasir tetap ditulis, karena penutupan
-- kasir hari itu sendiri tetap terjadi terlepas dari ada/tidaknya selisih.
create function public.tutup_kasir_harian(
  p_tanggal     date,
  p_wadah_id    bigint,
  p_saldo_fisik numeric,
  p_catatan     text default null
) returns numeric
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid     uuid := (select auth.uid());
  v_sistem  numeric;
  v_selisih numeric;
begin
  if privat.peran_saya() is null then
    raise exception 'Harus login' using errcode = '42501';
  end if;

  select saldo into v_sistem from public.v_saldo_kas where id = p_wadah_id;
  if v_sistem is null then
    raise exception 'Wadah % tidak ditemukan', p_wadah_id using errcode = 'P0010';
  end if;

  v_selisih := p_saldo_fisik - v_sistem;

  -- unique (tanggal, wadah_id) di tutup_kasir menolak penutupan kedua untuk
  -- tanggal + wadah yang sama -- sengaja tidak ditangkap dengan pesan
  -- sendiri di sini, dibiarkan naik sebagai 23505 dari constraint.
  insert into public.tutup_kasir (tanggal, wadah_id, saldo_sistem, saldo_fisik,
                                  catatan, ditutup_oleh)
  values (p_tanggal, p_wadah_id, v_sistem, p_saldo_fisik, p_catatan, v_uid);

  if v_selisih <> 0 then
    insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, ref_tabel,
                                    catatan, dicatat_oleh, shift_id)
    values (p_wadah_id, 'selisih_kas', v_selisih, 'tutup_kasir',
            coalesce(p_catatan, 'Selisih tutup kasir'), v_uid, privat.shift_terbuka());
  end if;

  return v_selisih;
end;
$$;

-- Revoke dari PUBLIC saja TIDAK CUKUP di Supabase: api.auto_expose_new_tables
-- memberi EXECUTE ke anon/authenticated/service_role secara INDIVIDUAL lewat
-- ALTER DEFAULT PRIVILEGES, bukan lewat pseudo-role PUBLIC -- jadi revoke
-- dari PUBLIC tidak menyentuh grant anon tersebut. Ketiga function ini
-- SECURITY DEFINER dan menembus RLS, jadi anon yang masih bisa memanggilnya
-- berarti siapa pun di internet bisa memindahkan atau mencatat uang palsu.
revoke execute on function public.catat_kas(bigint, text, numeric, text) from public;
revoke execute on function public.catat_kas(bigint, text, numeric, text) from anon;
grant  execute on function public.catat_kas(bigint, text, numeric, text) to authenticated;

revoke execute on function public.transfer_kas(bigint, bigint, numeric, text) from public;
revoke execute on function public.transfer_kas(bigint, bigint, numeric, text) from anon;
grant  execute on function public.transfer_kas(bigint, bigint, numeric, text) to authenticated;

revoke execute on function public.tutup_kasir_harian(date, bigint, numeric, text) from public;
revoke execute on function public.tutup_kasir_harian(date, bigint, numeric, text) from anon;
grant  execute on function public.tutup_kasir_harian(date, bigint, numeric, text) to authenticated;
