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
--
-- Inventaris kode yang sudah terpakai per hari ini: P0001 (ledger
-- append-only), P0002 (prasyarat penjualan belum terpenuhi), P0003 (produk
-- tidak ditemukan), P0004 (kuantitas harus positif), P0005, P0006, P0007,
-- P0008, P0009, P0010 (wadah kas tidak ditemukan), P0011, P0012, P0013,
-- P0014, P0015, P0016 (slot bean tidak diisi lot yang sah), P0017 (tanggal
-- tutup kasir bukan hari ini, di bawah), P0018 (lot bean habis).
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

  -- Wadah diperiksa lebih dulu supaya id yang salah ketik muncul sebagai
  -- pesan yang bisa dibaca kasir, bukan sebagai 23503 "violates foreign key
  -- constraint kas_gerakan_wadah_id_fkey" dari FK yang meledak jauh di bawah.
  -- Artinya identik dengan penjagaan wadah di tutup_kasir_harian(), jadi
  -- errcode-nya sengaja dipakai bersama (P0010), sesuai kebijakan di atas.
  if not exists (select 1 from public.kas_wadah where id = p_wadah_id) then
    raise exception 'Wadah % tidak ditemukan', p_wadah_id using errcode = 'P0010';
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
  -- Kedua wadah diperiksa, bukan hanya p_dari: baris keluar ditulis lebih
  -- dulu, jadi p_ke yang salah ketik baru meledak sebagai 23503 pada insert
  -- KEDUA -- di dalam transaksi yang sama sehingga tidak ada baris tertinggal,
  -- tapi dengan pesan yang tidak memberi tahu wadah mana yang salah. Sama
  -- seperti catat_kas() di atas, arti kodenya identik dengan P0010 milik
  -- tutup_kasir_harian().
  if not exists (select 1 from public.kas_wadah where id = p_dari) then
    raise exception 'Wadah % tidak ditemukan', p_dari using errcode = 'P0010';
  end if;
  if not exists (select 1 from public.kas_wadah where id = p_ke) then
    raise exception 'Wadah % tidak ditemukan', p_ke using errcode = 'P0010';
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
  v_tutup   bigint;
begin
  if privat.peran_saya() is null then
    raise exception 'Harus login' using errcode = '42501';
  end if;

  -- Hanya hari ini yang boleh ditutup.
  --
  -- v_sistem di bawah adalah sum() SELURUH kas_gerakan wadah ini tanpa filter
  -- tanggal, dan baris selisih_kas yang ditulis di bawah memakai terjadi_pada
  -- default now(). Menutup hari kemarin SETELAH penjualan hari ini masuk
  -- karena itu menulis baris koreksi sebesar (fisik kemarin - saldo hari ini)
  -- yang bertanggal HARI INI: saldo hari ini terseret turun sampai sama
  -- dengan hitungan fisik kemarin, dan penjualan sehari penuh terserap diam-
  -- diam ke dalam satu baris "selisih".
  --
  -- Memfilter saldo per tanggal TIDAK cukup memperbaikinya: baris selisih_kas
  -- tetap bertanggal now() dan tetap merusak saldo hari ini. Penutupan
  -- backdated yang benar butuh DUA hal sekaligus -- saldo yang berbatas
  -- tanggal DAN terjadi_pada yang ikut mundur -- dan itu fitur Stage 1, bukan
  -- tambalan. Sampai saat itu tiba, menolak lebih jujur daripada menghitung
  -- angka yang salah.
  if p_tanggal <> current_date then
    raise exception 'Tutup kasir hanya untuk hari ini (%), bukan %',
      current_date, p_tanggal using errcode = 'P0017';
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
  values (p_tanggal, p_wadah_id, v_sistem, p_saldo_fisik, p_catatan, v_uid)
  returning id into v_tutup;

  -- ref_id diisi, bukan hanya ref_tabel. Baris selisih_kas adalah satu-satunya
  -- baris ledger kas yang lahir dari ketidakcocokan uang fisik; tanpa ref_id
  -- ia hanya bisa ditebak lewat wadah_id plus stempel waktu yang mendekati,
  -- padahal pasangan (ref_tabel, ref_id) sudah punya indeks dan sudah jadi
  -- konvensi baris ledger lain (buat_transaksi, catat_pembelian_bean).
  -- Ketertelusuran baris koreksi uang layak ada sebelum uang sungguhan lewat.
  if v_selisih <> 0 then
    insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, ref_tabel,
                                    ref_id, catatan, dicatat_oleh, shift_id)
    values (p_wadah_id, 'selisih_kas', v_selisih, 'tutup_kasir', v_tutup,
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
