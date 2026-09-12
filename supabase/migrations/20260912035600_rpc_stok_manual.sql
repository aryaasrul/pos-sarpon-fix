-- Dua RPC untuk perubahan stok di luar penjualan: opname (rekonsiliasi ke
-- hasil timbang fisik) dan keluar-stok manual (waste, sample).
--
-- Ledger stok_gerakan bersifat append-only (lihat trigger
-- stok_gerakan_append_only di 20260910150942_stok_gerakan.sql) -- bug sistem
-- lama adalah MENIMPA saldo, sampai 13 dari 35 bahan bersaldo negatif karena
-- potongan ganda tidak pernah bisa ditelusuri baris mana yang salah. Karena
-- itu catat_opname() TIDAK PERNAH UPDATE apa pun: ia menghitung selisih
-- antara hasil timbang fisik dan saldo yang dihitung dari v_stok_bahan, lalu
-- menulis SATU baris koreksi sebesar selisih itu. Constraint
-- arah_sesuai_jenis sengaja tidak membatasi tanda `jumlah` untuk jenis
-- 'opname' -- selisih boleh naik (fisik lebih banyak) atau turun (fisik
-- lebih sedikit), dan kedua arah harus bisa ditulis oleh function yang sama.
create function public.catat_opname(
  p_bahan_id     bigint,
  p_jumlah_fisik numeric,
  p_catatan      text default null
) returns numeric
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid     uuid := (select auth.uid());
  v_lacak   boolean;
  v_sistem  numeric;
  v_selisih numeric;
begin
  if privat.peran_saya() is null then
    raise exception 'Harus login' using errcode = '42501';
  end if;

  -- Hasil timbang fisik tidak pernah negatif. Nol TETAP VALID -- rak yang
  -- ternyata kosong adalah opname yang sah, justru saat koreksinya paling
  -- penting. Ini memeriksa `p_jumlah_fisik`, orang yang mengetik angka
  -- timbangan -- satu-satunya input manusia di kedua RPC ini.
  if p_jumlah_fisik < 0 then
    raise exception 'Jumlah fisik hasil timbang tidak boleh negatif' using errcode = 'P0007';
  end if;

  -- Dua kegagalan berbeda dipisah lewat query ke public.bahan langsung,
  -- bukan lewat v_stok_bahan: view itu hanya berisi bahan dengan
  -- lacak_stok = true, jadi ia melebur "bahan tidak ada" dan "bahan ada
  -- tapi tidak dilacak" menjadi satu NULL yang sama. Pesan yang ditulis
  -- untuk kasus kedua ("tidak dilacak stoknya") menyesatkan kalau yang
  -- sebenarnya terjadi adalah bahan itu tidak pernah ada -- pembaca akan
  -- mencari kolom lacak_stok pada baris yang tidak ada.
  select lacak_stok into v_lacak from public.bahan where id = p_bahan_id;
  if not found then
    raise exception 'Bahan % tidak ditemukan', p_bahan_id using errcode = 'P0008';
  end if;
  if not v_lacak then
    raise exception 'Bahan % tidak dilacak stoknya', p_bahan_id using errcode = 'P0006';
  end if;

  -- Bahan sudah dipastikan ada dan lacak_stok, jadi v_stok_bahan (yang
  -- mengagregasi persis himpunan bahan itu) pasti punya baris untuknya --
  -- tidak perlu lagi menjaga terhadap NULL di sini.
  select stok into v_sistem from public.v_stok_bahan where id = p_bahan_id;

  v_selisih := p_jumlah_fisik - v_sistem;

  -- Fisik sudah sama dengan sistem: tidak ada apa pun untuk dikoreksi, dan
  -- stok_gerakan.jumlah <> 0 melarang baris selisih nol -- jadi berhenti di
  -- sini, bukan mencoba insert lalu gagal di check constraint.
  if v_selisih = 0 then
    return 0;
  end if;

  insert into public.stok_gerakan (bahan_id, jenis, jumlah, catatan, dicatat_oleh)
  values (p_bahan_id, 'opname', v_selisih, p_catatan, v_uid);

  return v_selisih;
end;
$$;

-- Keluar stok yang bukan penjualan: waste (rusak/tumpah/kadaluarsa) dan
-- sample (dicicipkan, tidak dijual). Arah selalu keluar (negatif) --
-- ditentukan oleh function, bukan oleh tanda yang dikirim caller, supaya
-- p_jumlah selalu berarti "berapa banyak yang hilang", bukan bisa disalah-
-- gunakan untuk menambah stok lewat jenis yang seharusnya hanya mengurangi.
create function public.catat_keluar_stok(
  p_bahan_id bigint,
  p_jumlah   numeric,
  p_jenis    text,
  p_catatan  text default null
) returns bigint
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid uuid := (select auth.uid());
  v_id  bigint;
begin
  if privat.peran_saya() is null then
    raise exception 'Harus login' using errcode = '42501';
  end if;
  if p_jenis not in ('waste','sample') then
    raise exception 'Jenis % tidak boleh lewat catat_keluar_stok', p_jenis
      using errcode = 'P0005';
  end if;
  if p_jumlah <= 0 then
    raise exception 'Jumlah harus positif; arah keluar ditentukan sistem'
      using errcode = 'P0004';
  end if;

  insert into public.stok_gerakan (bahan_id, jenis, jumlah, catatan, dicatat_oleh)
  values (p_bahan_id, p_jenis, -p_jumlah, p_catatan, v_uid)
  returning id into v_id;

  return v_id;
end;
$$;

-- Revoke dari PUBLIC saja TIDAK CUKUP di Supabase: api.auto_expose_new_tables
-- memberi EXECUTE ke anon/authenticated/service_role secara INDIVIDUAL lewat
-- ALTER DEFAULT PRIVILEGES, bukan lewat pseudo-role PUBLIC -- jadi revoke
-- dari PUBLIC tidak menyentuh grant anon tersebut. Revoke dari anon di
-- bawah ini bukan duplikat; keduanya menyasar target berbeda dan sama-sama
-- diperlukan. Kedua function ini SECURITY DEFINER dan menembus RLS, jadi
-- anon yang masih bisa memanggilnya berarti siapa pun di internet bisa
-- menulis koreksi stok palsu.
revoke execute on function public.catat_opname(bigint, numeric, text) from public;
revoke execute on function public.catat_opname(bigint, numeric, text) from anon;
grant  execute on function public.catat_opname(bigint, numeric, text) to authenticated;

revoke execute on function public.catat_keluar_stok(bigint, numeric, text, text) from public;
revoke execute on function public.catat_keluar_stok(bigint, numeric, text, text) from anon;
grant  execute on function public.catat_keluar_stok(bigint, numeric, text, text) to authenticated;
