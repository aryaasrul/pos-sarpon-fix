-- Penjaga stok buku di buat_transaksi (spec docs/specs/2026-10-24-buku-design.md).
-- Fungsi disalin dari 20260911141313_rpc_buat_transaksi.sql tanpa perubahan lain
-- selain deklarasi v_buku_nama dan blok penjaga sebelum pemotongan stok.
-- Signature tidak berubah; hak akses lama tetap melekat pada create or replace,
-- tiga statement di bawah hanya memastikannya.

create or replace function public.buat_transaksi(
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
  v_bean_row  public.bahan%rowtype;
  v_bean_stok numeric;
  v_slot_bean boolean;
  v_buku_nama text;
begin
  -- Penjagaan identitas memakai privat.peran_saya(), BUKAN sekadar
  -- `v_uid is null`. peran_saya() adalah `where id = auth.uid() and aktif`,
  -- jadi ia menolak dua hal sekaligus: pemanggil tanpa klaim sub (auth.uid()
  -- NULL) DAN pengguna yang barisnya sudah dinonaktifkan. Keduanya penting:
  -- public.pengguna sengaja TIDAK diberi hak DELETE ke authenticated (lihat
  -- 20260912154519_kunci_hak_akses.sql) karena pengguna tidak pernah dihapus,
  -- hanya dinonaktifkan -- `aktif = false` ITULAH mekanisme offboarding.
  -- Versi sebelumnya di sini hanya memeriksa auth.uid(), sehingga kasir yang
  -- sudah dinonaktifkan tetap bisa menulis penjualan (terbukti langsung: ia
  -- mendapat nomor struk, potongan stok, dan baris kas) padahal RPC lain --
  -- catat_opname(), catat_keluar_stok(), tutup_kasir_harian(), catat_kas(),
  -- transfer_kas(), catat_pembelian_bean(), batalkan_transaksi() -- semuanya
  -- sudah menolaknya. Jalur tulis bernilai paling tinggi justru jalur yang
  -- paling longgar. v_uid tetap dipakai untuk mengisi kolom dicatat_oleh.
  if privat.peran_saya() is null then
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

    -- -----------------------------------------------------------------------
    -- Validasi slot bean. Sebelum ini satu-satunya batasan atas bahan_bean_id
    -- adalah FK ke bahan(id): tidak ada pemeriksaan bahwa ia BEAN, bahwa ia
    -- AKTIF, atau bahwa ia masih ada isinya. Akibatnya kasir bisa mengirim id
    -- bahan apa pun. Terbukti langsung: produk berslot 15 g bean dengan lot
    -- sah Rp 145/g dijual dengan bahan_bean_id sebuah baris 'Air' (jenis
    -- non_bean, aktif = false, Rp 1/ml, stok 0) -- penjualan BERHASIL dengan
    -- total 1000 alih-alih 3000, bean_snapshot tertulis 'Air', dan stok bahan
    -- itu terdorong ke -15. bahan maupun bahan_harga keduanya
    -- `for select using (true)` dan di-grant ke authenticated, jadi setiap
    -- kasir bisa membaca seluruh harga dan memilih yang paling murah.
    --
    -- Ini bukan cuma soal penyalahgunaan yang disengaja. v_harga_produk
    -- menyaring lot ke `aktif and stok > 0`, jadi papan menunya benar -- tapi
    -- lot yang habis di tengah shift meninggalkan id basi di keranjang yang
    -- sudah terbuka, dan tanpa penjagaan ini RPC menjualnya ke stok negatif.
    -- Resep-lah yang berwenang menentukan apakah ada slot bean, bukan client.
    -- -----------------------------------------------------------------------
    v_slot_bean := exists (
      select 1 from public.resep_baris rb
      where rb.resep_versi_id = v_versi and rb.peran = 'bean'
    );

    if v_slot_bean then
      -- Resep butuh bean tapi client tidak memilih lot. Sebelumnya kasus ini
      -- "kebetulan" benar: hitung_hpp() mengembalikan NULL dan kolom
      -- hpp_satuan not null menolak insert dengan 23502 -- penolakan yang
      -- tepat lewat error yang tidak menjelaskan apa-apa ke kasir. Diangkat
      -- jadi error eksplisit; artinya sama dengan kasus di bawah (slot bean
      -- tidak diisi lot yang sah), jadi errcode-nya pun sama.
      if v_bean is null then
        raise exception 'Produk % (%) memerlukan pilihan lot bean',
          v_produk.id, v_produk.nama using errcode = 'P0016';
      end if;

      select * into v_bean_row from public.bahan where id = v_bean;
      if not found or v_bean_row.jenis <> 'bean' or not v_bean_row.aktif then
        raise exception 'Bahan % bukan lot bean yang aktif', v_bean
          using errcode = 'P0016';
      end if;

      -- KEPUTUSAN: lot bean dengan stok <= 0 DITOLAK.
      --
      -- Alasan memilih menolak. (1) Konsistensi dengan papan menu: spec §4.4
      -- mendefinisikan v_harga_produk sebagai "produk × lot bean yang masih
      -- bersisa", dan view itu menyaring `v.stok > 0`. RPC yang menerima lot
      -- kosong berarti menerima sesuatu yang tidak pernah ditawarkan menu --
      -- persis celah yang dipakai eksploit di atas. (2) Alasan rombak ini ada
      -- adalah 13 dari 35 bahan bersaldo negatif; menulis 'jual' ke lot yang
      -- sudah nol adalah cara membuat saldo negatif yang baru.
      --
      -- Harga yang dibayar: kasir yang lotnya habis TEPAT di tengah tuang
      -- tidak bisa menyelesaikan penjualan dari lot itu. Itu diterima, karena
      -- penolakannya sempit dan jalan keluarnya jelas: yang ditolak hanya lot
      -- yang BENAR-BENAR nol, dan kasir tinggal memilih lot lain yang memang
      -- sedang ia tuang, atau owner mencatat pembelian lot baru lewat
      -- catat_pembelian_bean(). Penjualannya tidak hilang, cuma lot-nya harus
      -- jujur.
      --
      -- Yang SENGAJA TIDAK dilakukan: menolak `stok < jumlah resep × qty`.
      -- Lot bersisa 5 g yang dipakai menuang 15 g adalah selisih timbangan
      -- yang wajar dan direkonsiliasi lewat catat_opname(); menolaknya berarti
      -- menolak penjualan yang justru DITAWARKAN menu, yakni ketidakcocokan
      -- baru antara view dan RPC. Ambangnya sengaja sama persis dengan
      -- ambang v_harga_produk: stok > 0.
      select stok into v_bean_stok from public.v_stok_bahan where id = v_bean;
      if coalesce(v_bean_stok, 0) <= 0 then
        raise exception 'Lot bean % (%) sudah habis', v_bean, v_bean_row.nama
          using errcode = 'P0018';
      end if;
    else
      -- Resep tidak punya slot bean (buku, produk 'tetap'). bahan_bean_id yang
      -- terlanjur dikirim client dibuang di sini supaya bahan_bean_id dan
      -- bean_snapshot pada baris penjualan tidak pernah bercerita soal bean
      -- yang tidak ada di resepnya. hitung_hpp() memang sudah mengabaikannya,
      -- tapi kolom snapshot-nya tidak.
      v_bean := null;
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

    -- Buku (bahan jenis 'barang') tidak boleh dijual melebihi stok. Berbeda dengan
    -- bean (selisih timbangan wajar, stok boleh minus), buku dihitung per eksemplar:
    -- stok kurang berarti salah catat. Hanya barang yang dilacak stoknya dikunci
    -- (cup/tutup tidak, agar penjualan tidak antre atau deadlock di satu baris). Baris bahan dikunci supaya dua penjualan
    -- bersamaan atas stok terakhir tidak sama-sama lolos. Pengecekan membaca
    -- stok_gerakan termasuk baris yang baru ditulis oleh baris item sebelumnya
    -- dalam panggilan yang sama, jadi sifatnya kumulatif.
    perform 1 from public.bahan bk
    where bk.jenis = 'barang' and bk.lacak_stok
      and bk.id in (select rb.bahan_id from public.resep_baris rb
                    where rb.resep_versi_id = v_versi and rb.bahan_id is not null)
    for update;

    select bk.nama into v_buku_nama
    from public.resep_baris rb
    join public.bahan bk on bk.id = rb.bahan_id and bk.jenis = 'barang'
    join public.v_stok_bahan s on s.id = bk.id
    where rb.resep_versi_id = v_versi
      and s.stok < rb.jumlah * v_qty
    limit 1;
    if found then
      raise exception 'Stok buku % tidak cukup', v_buku_nama using errcode = 'P0019';
    end if;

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

revoke execute on function public.buat_transaksi(jsonb, bigint, uuid, text) from public;
revoke execute on function public.buat_transaksi(jsonb, bigint, uuid, text) from anon;
grant  execute on function public.buat_transaksi(jsonb, bigint, uuid, text) to authenticated;
