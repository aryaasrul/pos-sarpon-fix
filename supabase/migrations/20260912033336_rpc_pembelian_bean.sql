-- Beli bean adalah satu kejadian yang sekaligus melahirkan lot (bahan), harga
-- belinya, gram masuk ke stok, dan uang yang keluar dari kas. Keempat
-- penulisan di bawah terjadi dalam satu transaksi database -- sama seperti
-- buat_transaksi() adalah jalur tunggal penjualan, function ini adalah jalur
-- tunggal pembelian bean. Ini yang membuat hitung_hpp() (Task 8) tidak pernah
-- bertemu lot yang punya stok tapi tidak punya harga: keduanya selalu lahir
-- bersamaan di sini.
--
-- Penyimpangan dari draf brief:
--   * Penjagaan "hanya owner" ditulis dengan `is distinct from`, bukan
--     `<> 'owner'` polos seperti draf. privat.peran_saya() mengembalikan NULL
--     untuk pemanggil authenticated yang tidak punya klaim 'sub' (auth.uid()
--     NULL). Dengan `<> 'owner'`, `NULL <> 'owner'` bernilai NULL, dan
--     `if NULL then ... end if;` di plpgsql TIDAK PERNAH meledak -- exception
--     tidak pernah dilempar, sehingga pemanggil authenticated tanpa identitas
--     lolos dari penjagaan owner dan bisa mencatat pembelian atas nama tidak
--     ada siapa-siapa. `is distinct from` memperlakukan NULL sebagai
--     "bukan owner", jadi selalu ditolak. Dikunci oleh test "pemanggil tanpa
--     auth.uid() ditolak" di 09_pembelian_bean.sql.
create function public.catat_pembelian_bean(
  p_nama        text,
  p_roaster     text,
  p_proses      text,
  p_tgl_roast   date,
  p_gram        numeric,
  p_harga_total numeric,
  p_wadah_id    bigint,
  p_kelompok    text default null
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid   uuid := (select auth.uid());
  v_lot   bigint;
  v_shift bigint := privat.shift_terbuka();
begin
  if privat.peran_saya() is distinct from 'owner' then
    raise exception 'Hanya owner yang boleh mencatat pembelian' using errcode = '42501';
  end if;
  if p_gram <= 0 then
    raise exception 'Gram harus lebih dari nol' using errcode = 'P0004';
  end if;

  -- 1. Lot baru. Satu pembelian = satu baris bahan baru (bukan menambah stok
  -- ke lot lama), sesuai model "satu lot bean = satu baris" di bahan_dan_harga.
  insert into public.bahan (nama, jenis, satuan, lacak_stok, kelompok,
                            roaster, proses, tgl_roast, tgl_terima)
  values (p_nama, 'bean', 'gram', true, p_kelompok,
          p_roaster, p_proses, p_tgl_roast, current_date)
  returning id into v_lot;

  -- 2. Harga per gram, diturunkan dari total yang dibayar. hitung_hpp() tidak
  -- bisa lagi mengembalikan NULL untuk lot ini karena baris ini selalu ada.
  insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari, catatan)
  values (v_lot, p_harga_total / p_gram, current_date,
          format('Pembelian %s gram seharga %s', p_gram, p_harga_total));

  -- 3. Stok masuk. jenis 'beli' mewajibkan jumlah positif (arah_sesuai_jenis).
  insert into public.stok_gerakan (bahan_id, jenis, jumlah, ref_tabel, ref_id, dicatat_oleh)
  values (v_lot, 'beli', p_gram, 'bahan', v_lot, v_uid);

  -- 4. Uang keluar. kategori 'belanja_bahan' bertipe_akun 'persediaan', BUKAN
  -- 'beban' -- pembelian stok bukan biaya operasional yang mengurangi laba
  -- saat dibeli, melainkan aset yang baru jadi beban lewat HPP saat terjual.
  insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, ref_tabel, ref_id,
                                  dicatat_oleh, shift_id, catatan)
  values (p_wadah_id, 'belanja_bahan', -p_harga_total, 'bahan', v_lot, v_uid, v_shift,
          format('Beli %s', p_nama));

  return v_lot;
end;
$$;

-- Revoke dari PUBLIC saja TIDAK CUKUP di Supabase: api.auto_expose_new_tables
-- memberi EXECUTE ke anon/authenticated/service_role secara INDIVIDUAL lewat
-- ALTER DEFAULT PRIVILEGES, bukan lewat pseudo-role PUBLIC -- jadi revoke dari
-- PUBLIC tidak menyentuh grant anon tersebut. Revoke dari anon di bawah ini
-- bukan duplikat; keduanya menyasar target berbeda dan sama-sama diperlukan.
-- function ini SECURITY DEFINER dan menembus RLS, jadi anon yang masih bisa
-- memanggilnya berarti siapa pun di internet bisa mencatat pembelian palsu.
revoke execute on function
  public.catat_pembelian_bean(text, text, text, date, numeric, numeric, bigint, text)
  from public;
revoke execute on function
  public.catat_pembelian_bean(text, text, text, date, numeric, numeric, bigint, text)
  from anon;
grant execute on function
  public.catat_pembelian_bean(text, text, text, date, numeric, numeric, bigint, text)
  to authenticated;
