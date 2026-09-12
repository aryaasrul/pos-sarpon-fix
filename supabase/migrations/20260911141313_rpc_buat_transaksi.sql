-- buat_transaksi() adalah JALUR TUNGGAL penjualan: header, baris, gerakan stok,
-- dan gerakan kas ditulis di sini, dalam satu transaksi database.
--
-- Ini SATU-SATUNYA tempat stok_gerakan berjenis 'jual' lahir. Sistem lama
-- memotong stok dua kali (trigger di tabel item DAN RPC), sampai 13 dari 35
-- bahan bersaldo negatif. Karena itu tabel transaksi dan transaksi_item
-- sengaja TIDAK punya trigger apa pun, dan keduanya tidak punya policy INSERT
-- sama sekali -- function SECURITY DEFINER inilah satu-satunya cara baris
-- penjualan masuk.
--
-- Harga dan HPP TIDAK PERNAH diterima dari client: p_items hanya membawa
-- produk_id, bahan_bean_id, dan qty. Uang dihitung di sini lewat
-- hitung_hpp()/hitung_harga_jual(), sumber kebenaran tunggal rumus harga.
--
-- Penyimpangan yang disengaja dari draf brief, semuanya bermuara pada satu
-- prinsip: lebih baik gagal keras daripada menulis penjualan separuh benar.
--   * p_items kosong/bukan array ditolak (22023). Draf lama meneruskannya
--     sampai kas_gerakan gagal di check (jumlah <> 0) dengan pesan yang tidak
--     menjelaskan apa-apa.
--   * produk tanpa resep aktif ditolak (P0002). Ini lubang paling berbahaya:
--     resep_aktif() NULL membuat hitung_hpp() mengembalikan 0 (bukan NULL,
--     karena tidak ada baris resep yang harganya tak diketahui), sehingga
--     penjualan akan tercatat seharga 0, berlaba 0, dan tanpa potongan stok
--     -- diam-diam, tanpa error.
--   * total header diambil dari sum(transaksi_item.total), kolom generated
--     yang sudah tersimpan, bukan dari akumulator di dalam loop. Dengan begitu
--     header dijamin sama persis dengan jumlah barisnya, apa pun pembulatan
--     numeric(14,2) yang terjadi saat baris disimpan.
-- HPP NULL (harga bahan belum diketahui) sengaja TIDAK di-coalesce jadi 0:
-- transaksi_item.hpp_satuan not null akan menolaknya, dan penolakan itu
-- memang yang diinginkan.
create function public.buat_transaksi(
  p_items             jsonb,
  p_wadah_id          bigint,
  p_client_request_id uuid default null,
  p_catatan           text default null
) returns jsonb
language plpgsql security definer set search_path = public, privat, pg_temp as $$
declare
  v_uid       uuid    := (select auth.uid());
  v_shift     bigint;
  v_trx       public.transaksi%rowtype;
  v_item      jsonb;
  v_produk    public.produk%rowtype;
  v_versi     bigint;
  v_bean      bigint;
  v_qty       integer;
  v_hpp       numeric;
  v_harga     numeric;
  v_total     numeric;
  v_item_id   bigint;
  v_baris     record;
  v_bean_nama text;
begin
  if v_uid is null then
    raise exception 'Harus login' using errcode = '42501';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0 then
    raise exception 'p_items harus berupa array JSON berisi minimal satu baris'
      using errcode = '22023';
  end if;

  -- 0. Idempotency: kasir yang menekan "bayar" dua kali atau jaringan yang
  -- mengulang request tidak boleh menghasilkan dua penjualan. Panggilan ulang
  -- mengembalikan transaksi yang sudah ada, tanpa memotong stok lagi.
  --
  -- Semantik yang dipilih: p_client_request_id menandai REQUEST, bukan isi
  -- keranjang. Kalau kunci yang sama datang lagi dengan p_items atau
  -- p_wadah_id yang BERBEDA, yang dikembalikan tetap struk yang lama dan
  -- keranjang baru itu TIDAK dijual -- isinya tidak dibandingkan, dan tidak
  -- ada error. Ini trade-off baku kunci idempotency: melindungi dari
  -- penjualan kembar lebih penting daripada melayani client yang memakai
  -- ulang kunci, dan satu-satunya cara membedakan "retry" dari "keranjang
  -- baru yang kuncinya salah" adalah dengan mempercayai kunci itu. Client
  -- WAJIB membuat kunci baru untuk tiap keranjang baru; kalau tidak,
  -- penjualannya hilang tanpa sinyal. Perilaku ini dikunci oleh test
  -- "kunci sama dengan keranjang berbeda mengembalikan struk yang asli".
  --
  -- Kalau dua panggilan benar-benar berbarengan, unique (client_request_id)
  -- di tabel transaksi menjadi jaring terakhir: yang kalah gagal dengan
  -- 23505, bukan membuat penjualan kembar.
  if p_client_request_id is not null then
    select * into v_trx from public.transaksi
    where client_request_id = p_client_request_id;
    if found then
      return to_jsonb(v_trx);
    end if;
  end if;

  -- 1. Shift wajib terbuka: tanpa shift, uang penjualan tidak punya tempat
  -- pulang saat tutup kasir.
  v_shift := privat.shift_terbuka();
  if v_shift is null then
    raise exception 'Belum ada shift yang dibuka' using errcode = 'P0002';
  end if;

  -- 2. Header. Total diisi 0 dulu, lalu dihitung dari barisnya di langkah 4.
  insert into public.transaksi (nomor, shift_id, wadah_id, total, catatan, dicatat_oleh,
                                client_request_id)
  values (public.nomor_transaksi(), v_shift, p_wadah_id, 0, p_catatan, v_uid,
          p_client_request_id)
  returning * into v_trx;

  -- 3. Per item
  for v_item in select * from jsonb_array_elements(p_items)
  loop
    v_bean := nullif(v_item ->> 'bahan_bean_id', '')::bigint;
    v_qty  := (v_item ->> 'qty')::integer;

    select * into v_produk from public.produk where id = (v_item ->> 'produk_id')::bigint;
    if not found then
      raise exception 'Produk % tidak ditemukan', v_item ->> 'produk_id'
        using errcode = 'P0003';
    end if;

    v_versi := public.resep_aktif(v_produk.id, v_trx.terjadi_pada::date);
    if v_versi is null then
      raise exception 'Produk % (%) belum punya resep yang berlaku pada %',
        v_produk.id, v_produk.nama, v_trx.terjadi_pada::date
        using errcode = 'P0002';
    end if;

    -- Harga dan HPP DIHITUNG DI SERVER, tidak diterima dari client.
    v_hpp   := public.hitung_hpp(v_produk.id, v_bean, v_trx.terjadi_pada::date);
    v_harga := public.hitung_harga_jual(v_produk.id, v_hpp);

    select nama into v_bean_nama from public.bahan where id = v_bean;

    insert into public.transaksi_item
      (transaksi_id, produk_id, resep_versi_id, bahan_bean_id, nama_snapshot,
       bean_snapshot, qty, harga_satuan, hpp_satuan)
    values (v_trx.id, v_produk.id, v_versi, v_bean, v_produk.nama,
            v_bean_nama, v_qty, v_harga, v_hpp)
    returning id into v_item_id;

    -- Potong stok untuk tiap baris resep yang bahannya dilacak.
    -- Ini SATU-SATUNYA tempat stok_gerakan jenis 'jual' ditulis: tepat satu
    -- baris per (baris penjualan × bahan terlacak), sebesar jumlah resep × qty.
    -- Bahan dengan lacak_stok = false (cup, tutup) tersaring oleh join ini.
    for v_baris in
      select coalesce(rb.bahan_id, v_bean) as bahan_id, rb.jumlah
      from public.resep_baris rb
      join public.bahan b on b.id = coalesce(rb.bahan_id, v_bean)
      where rb.resep_versi_id = v_versi and b.lacak_stok
    loop
      insert into public.stok_gerakan
        (bahan_id, jenis, jumlah, ref_tabel, ref_id, dicatat_oleh, terjadi_pada)
      values (v_baris.bahan_id, 'jual', -(v_baris.jumlah * v_qty),
              'transaksi_item', v_item_id, v_uid, v_trx.terjadi_pada);
    end loop;
  end loop;

  -- 4. Total diambil dari kolom generated transaksi_item.total supaya header
  -- tidak pernah berbeda dari jumlah barisnya.
  select sum(ti.total) into v_total
  from public.transaksi_item ti
  where ti.transaksi_id = v_trx.id;

  update public.transaksi set total = v_total where id = v_trx.id returning * into v_trx;

  -- 5. Uang masuk. Satu baris kas per transaksi, kategori 'penjualan'
  -- (tipe_akun 'pendapatan'), positif karena uang masuk ke wadah.
  insert into public.kas_gerakan
    (wadah_id, kategori_kode, jumlah, ref_tabel, ref_id, dicatat_oleh, shift_id, terjadi_pada)
  values (p_wadah_id, 'penjualan', v_total, 'transaksi', v_trx.id, v_uid, v_shift,
          v_trx.terjadi_pada);

  return to_jsonb(v_trx);
end;
$$;

-- Revoke dari PUBLIC saja TIDAK CUKUP di Supabase: api.auto_expose_new_tables
-- memberi EXECUTE ke anon/authenticated/service_role secara INDIVIDUAL lewat
-- ALTER DEFAULT PRIVILEGES, bukan lewat pseudo-role PUBLIC -- jadi revoke dari
-- PUBLIC tidak menyentuh grant anon tersebut. Revoke dari anon di bawah ini
-- bukan duplikat dari baris di atasnya; keduanya menyasar target yang berbeda
-- dan sama-sama diperlukan. Di function ini taruhannya paling tinggi: ia
-- SECURITY DEFINER dan menembus RLS, jadi anon yang masih bisa memanggilnya
-- berarti siapa pun di internet bisa menulis penjualan.
revoke execute on function public.buat_transaksi(jsonb, bigint, uuid, text) from public;
revoke execute on function public.buat_transaksi(jsonb, bigint, uuid, text) from anon;
grant  execute on function public.buat_transaksi(jsonb, bigint, uuid, text) to authenticated;
