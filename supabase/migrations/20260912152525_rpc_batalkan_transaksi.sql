-- Pembatalan BUKAN delete. Transaksi ditandai batal dan ledger diberi baris
-- pembalik, sehingga riwayat dan alasannya tetap utuh -- persis prinsip yang
-- sama dengan catat_opname()/catat_keluar_stok() di stok, dan
-- transfer_kas()/tutup_kasir_harian() di kas: append-only, tidak pernah
-- UPDATE/DELETE baris ledger (dan trigger stok_gerakan_append_only /
-- kas_gerakan_append_only menolaknya kalau dicoba).
--
-- Penyimpangan dari draf brief:
--   * Guard peran memakai `is distinct from 'owner'`, bukan `<> 'owner'`.
--     privat.peran_saya() bernilai NULL untuk pemanggil yang tidak punya
--     baris pengguna aktif (termasuk role authenticated tanpa klaim `sub`,
--     sehingga auth.uid() NULL) -- dan `NULL <> 'owner'` adalah NULL, bukan
--     TRUE, sehingga `if ... then raise` TIDAK PERNAH terpicu dan pemanggil
--     tak dikenal itu lolos begitu saja. `is distinct from` aman terhadap
--     NULL di kedua sisi.
--   * Kode error diganti. Draf brief memakai P0011 untuk "alasan kosong" dan
--     P0012 untuk "transaksi tidak ditemukan" -- tapi keduanya SUDAH dipakai
--     rpc_kas.sql untuk arti yang berbeda sama sekali (P0011 = "kategori kas
--     tidak dikenal", P0012 = "kategori transfer harus lewat transfer_kas()").
--     Sesuai aturan penomoran (kode boleh dipakai ulang HANYA kalau artinya
--     identik), tiga kondisi baru di function ini memakai P0013-P0015:
--       P0013 alasan pembatalan kosong/spasi
--       P0014 transaksi tidak ditemukan
--       P0015 transaksi sudah dibatalkan sebelumnya
--   * Revoke EXECUTE dari anon ditambahkan secara eksplisit. Di Supabase,
--     api.auto_expose_new_tables memberi EXECUTE ke anon/authenticated lewat
--     ALTER DEFAULT PRIVILEGES per-role, bukan lewat pseudo-role PUBLIC --
--     jadi "revoke ... from public" saja tidak menyentuh grant anon itu.
--     Function ini SECURITY DEFINER dan menembus RLS, jadi anon yang masih
--     bisa memanggilnya berarti siapa pun bisa membatalkan penjualan.
--
-- Baris resmi (transaksi, transaksi_item, stok_gerakan, kas_gerakan) yang
-- sudah ditulis buat_transaksi() TIDAK PERNAH disentuh: function ini hanya
-- INSERT baris pembalik baru dan UPDATE tiga kolom penanda batal di header.
create function public.batalkan_transaksi(p_transaksi_id bigint, p_alasan text)
returns void
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid uuid := (select auth.uid());
  v_trx public.transaksi%rowtype;
  v_g   record;
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh membatalkan transaksi' using errcode = '42501';
  end if;
  if coalesce(btrim(p_alasan), '') = '' then
    raise exception 'Alasan pembatalan wajib diisi' using errcode = 'P0013';
  end if;

  select * into v_trx from public.transaksi where id = p_transaksi_id for update;
  if not found then
    raise exception 'Transaksi % tidak ditemukan', p_transaksi_id using errcode = 'P0014';
  end if;
  if v_trx.dibatalkan_pada is not null then
    raise exception 'Transaksi % sudah dibatalkan', p_transaksi_id using errcode = 'P0015';
  end if;

  -- Balikkan setiap gerakan stok milik transaksi ini, SATU BARIS PEMBALIK
  -- PER BARIS ASLI -- bukan satu baris agregat -- supaya jumlah baris di
  -- ledger tetap mencerminkan jumlah kejadian nyata (baris resep × qty),
  -- persis simetris dengan cara buat_transaksi() menulisnya.
  for v_g in
    select sg.bahan_id, sg.jumlah
    from public.stok_gerakan sg
    join public.transaksi_item ti on ti.id = sg.ref_id
    where sg.ref_tabel = 'transaksi_item' and ti.transaksi_id = p_transaksi_id
  loop
    insert into public.stok_gerakan (bahan_id, jenis, jumlah, ref_tabel, ref_id,
                                     catatan, dicatat_oleh)
    values (v_g.bahan_id, 'koreksi', -v_g.jumlah, 'transaksi', p_transaksi_id,
            format('Pembatalan: %s', p_alasan), v_uid);
  end loop;

  -- Balikkan uangnya. shift_id memakai shift yang SEDANG terbuka saat
  -- pembatalan (boleh NULL kalau kasir sudah tutup kasir hari itu) -- bukan
  -- shift_id transaksi aslinya, karena shift itu sendiri mungkin sudah
  -- ditutup dan baris kas baru tidak boleh menempel ke shift yang sudah
  -- selesai.
  -- k.jumlah > 0 sengaja dipertahankan meski dibatalkan_pada di atas sudah
  -- mengunci jalur ini terhadap panggilan ganda: tanpa syarat ini, query
  -- akan menyasar baris positif ASLI *dan* baris pembalik negatif buatan
  -- panggilan sebelumnya sekaligus (keduanya sama-sama kategori_kode
  -- 'penjualan'), lalu membalik keduanya -- yang secara kebetulan saling
  -- meniadakan pada saldo, MENYEMBUNYIKAN bug pembatalan ganda alih-alih
  -- membocorkannya. Baris pembalik hanya boleh lahir dari baris penjualan
  -- ASLI (bertanda +), tidak pernah dari baris pembalik lain.
  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, ref_tabel, ref_id,
                                  catatan, dicatat_oleh, shift_id)
  select k.wadah_id, 'penjualan', -k.jumlah, 'transaksi', p_transaksi_id,
         format('Pembatalan: %s', p_alasan), v_uid, privat.shift_terbuka()
  from public.kas_gerakan k
  where k.ref_tabel = 'transaksi' and k.ref_id = p_transaksi_id
    and k.kategori_kode = 'penjualan' and k.jumlah > 0;

  update public.transaksi
  set dibatalkan_pada = now(), dibatalkan_oleh = v_uid, alasan_batal = p_alasan
  where id = p_transaksi_id;
end;
$$;

revoke execute on function public.batalkan_transaksi(bigint, text) from public;
revoke execute on function public.batalkan_transaksi(bigint, text) from anon;
grant  execute on function public.batalkan_transaksi(bigint, text) to authenticated;
