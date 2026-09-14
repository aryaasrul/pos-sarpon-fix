-- Anon key bersifat publik. Di sistem lama role anon memegang seluruh privilege
-- tabel (arwdDxtm) dan yang menahannya hanya RLS -- tanpa lapisan kedua.
-- Di sini grant itu dicabut, sehingga RLS bukan satu-satunya penjaga.
--
-- PENTING: pencabutan ini HANYA menyentuh tabel baru. Tabel lama
-- (transactions, ingredients, dst.) sengaja tidak disentuh karena aplikasi lama
-- masih dipakai berjualan sampai cutover.
revoke all on table
  public.pengguna, public.shift,
  public.bahan, public.bahan_harga,
  public.produk, public.resep_versi, public.resep_baris,
  public.stok_gerakan,
  public.kas_wadah, public.kas_kategori, public.kas_gerakan, public.tutup_kasir,
  public.transaksi, public.transaksi_item
from anon;

revoke all on public.v_stok_bahan   from anon;
revoke all on public.v_saldo_kas    from anon;
revoke all on public.v_harga_produk from anon;

-- Kolom identity (bigint generated always as identity) pada 12 dari 14 tabel
-- di atas masing-masing punya sequence implisit sendiri (mis. bahan_id_seq).
-- Sequence itu OBJEK KATALOG TERPISAH dari tabelnya -- `revoke all on table`
-- di atas TIDAK menyentuhnya. Default privilege Supabase memberi anon (dan
-- authenticated) hak rwU (SELECT+UPDATE+USAGE) pada setiap sequence baru,
-- persis mekanisme yang sama yang melatarbelakangi Item A untuk function.
-- Tanpa revoke ini anon masih bisa memanggil setval()/nextval() langsung ke
-- sequence-nya (memutar/melompat penomoran id) walau tidak sanggup menyentuh
-- baris tabelnya -- residual privilege yang bertentangan dengan klaim "anon
-- tidak punya privilege apa pun di tabel baru". pengguna dan kas_kategori
-- tidak disebut: pengguna berkunci uuid, kas_kategori berkunci kode text,
-- keduanya tidak punya sequence identity.
revoke all on sequence
  public.shift_id_seq, public.bahan_id_seq, public.bahan_harga_id_seq,
  public.produk_id_seq, public.resep_versi_id_seq, public.resep_baris_id_seq,
  public.stok_gerakan_id_seq, public.kas_wadah_id_seq, public.kas_gerakan_id_seq,
  public.tutup_kasir_id_seq, public.transaksi_id_seq, public.transaksi_item_id_seq,
  public.transaksi_nomor_seq
from anon;

-- Kolom identity dengan GENERATED ALWAYS tidak memerlukan privilege sequence
-- terpisah untuk INSERT biasa -- Postgres membaca/menaikkan nilainya secara
-- internal terlepas dari grant sequence si pemanggil (dibuktikan lewat
-- percobaan langsung: INSERT sebagai authenticated tetap berhasil walau
-- privilege sequence-nya dicabut total). Baris RPC (SECURITY DEFINER) yang
-- menulis lewat OVERRIDING SYSTEM VALUE juga berjalan sebagai pemilik tabel,
-- bukan sebagai authenticated. Karena itu authenticated pun tidak butuh
-- privilege apapun di sequence-sequence ini -- dicabut demi kerapian, bukan
-- karena ada yang bergantung padanya.
revoke all on sequence
  public.shift_id_seq, public.bahan_id_seq, public.bahan_harga_id_seq,
  public.produk_id_seq, public.resep_versi_id_seq, public.resep_baris_id_seq,
  public.stok_gerakan_id_seq, public.kas_wadah_id_seq, public.kas_gerakan_id_seq,
  public.tutup_kasir_id_seq, public.transaksi_id_seq, public.transaksi_item_id_seq,
  public.transaksi_nomor_seq
from authenticated;

-- ---------------------------------------------------------------------------
-- Grant eksplisit untuk authenticated sebagai lapisan kedua di belakang RLS.
--
-- PENTING: Supabase memberi authenticated privilege PENUH (arwdDxtm) di
-- setiap tabel/view baru lewat ALTER DEFAULT PRIVILEGES yang sama dengan
-- yang melatarbelakangi Item A -- BUKAN cuma anon. Tanpa `revoke all ...
-- from authenticated` di bawah ini lebih dulu, setiap `grant` yang lebih
-- sempit di bawahnya jadi tidak berarti apa-apa: privilege default yang
-- lebih luas tetap melekat di sampingnya. Ini ditemukan lewat pemeriksaan
-- langsung ke information_schema.role_table_grants sebelum migration ini
-- dianggap selesai (lihat task-14-report.md) -- bukan ditulis oleh
-- implementer sebelumnya, yang komentarnya di bawah mengasumsikan revoke
-- ini sudah terjadi padahal belum.
--
-- Setiap grant di bawah dicocokkan dengan policy yang benar-benar ada untuk
-- tabel itu (lihat migration masing-masing) DAN dengan pertanyaan "apakah
-- ada RPC SECURITY DEFINER yang benar-benar butuh grant langsung ini, atau
-- ini cuma jalan pintas mengelilinginya?" -- lihat catatan per tabel:
--
--   * pengguna, shift: TIDAK ADA RPC yang menulis ke tabel ini (diverifikasi
--     lewat pencarian "insert into public.pengguna/shift" di seluruh
--     migration -- nihil). Grant insert/update langsung ke authenticated
--     ADALAH jalur yang disengaja, bukan jalan pintas -- tidak ada RPC untuk
--     dilewati. pengguna & shift TIDAK diberi delete meski pengguna_kelola
--     berupa "for all": keduanya tidak pernah dihapus, hanya dinonaktifkan
--     (pengguna.aktif) atau ditutup (shift.ditutup_pada) -- grant yang lebih
--     sempit dari policy adalah lapisan pertahanan tambahan yang disengaja.
--   * bahan, bahan_harga, produk, resep_versi, resep_baris, kas_wadah:
--     tabel data MASTER/referensi, bukan ledger. catat_pembelian_bean()
--     memang bisa menulis bahan/bahan_harga sebagai efek samping mencatat
--     pembelian, tapi itu bukan satu-satunya jalur yang dimaksud -- owner
--     tetap perlu mengelola data master ini langsung (tambah bahan baru
--     tanpa pembelian, ubah resep, dst.) lewat UI CRUD biasa. Grant
--     insert/update/delete langsung adalah desain yang disengaja untuk
--     tabel non-ledger ini, sejalan dengan "Seluruh penulisan LEDGER
--     melewati RPC" -- klausa itu spesifik ke ledger, bukan ke semua tabel.
--   * stok_gerakan, kas_gerakan, transaksi, tutup_kasir: SEMUA penulisannya
--     (insert dan update) sudah dilakukan oleh RPC SECURITY DEFINER
--     (buat_transaksi, batalkan_transaksi, catat_pembelian_bean,
--     catat_opname, catat_keluar_stok, catat_kas, transfer_kas,
--     tutup_kasir_harian) yang berjalan sebagai pemilik tabel (postgres) --
--     grant langsung ke authenticated tidak pernah dibutuhkan oleh RPC
--     manapun. Sebelum tambalan ini, grant tersebut TIDAK memberi
--     kemampuan yang RPC butuhkan; ia cuma membuka jalan pintas di
--     sekeliling RPC yang melewati validasinya (lihat catatan detail di
--     bawah blok grant). Karena itu HANYA select yang diberi ke
--     authenticated untuk keempat tabel ini -- policy insert/update/"for
--     all" yang sudah ada TIDAK dihapus (lihat migration masing-masing),
--     cuma jadi tidak terjangkau tanpa grant tabel yang menyertainya. Ini
--     disengaja: kalau Stage 1 nanti benar-benar butuh jalur tulis langsung
--     (bukan lewat RPC), policy-nya sudah siap dipakai lagi -- tinggal
--     tambah grant, tanpa perlu menulis ulang policy. JANGAN kembalikan
--     grant ini hanya supaya policy yang "mati" itu hidup lagi tanpa
--     mempertimbangkan ulang apakah itu benar-benar diperlukan.
--   * transaksi_item, kas_kategori: TIDAK diberi insert/update/delete.
--     transaksi_item hanya pernah ditulis lewat buat_transaksi() (SECURITY
--     DEFINER); kas_kategori adalah tabel referensi yang diisi lewat
--     migration (kategori pos laporan laba rugi) dan hanya punya policy
--     SELECT (kas_kategori_baca) -- tidak ada policy tulis untuk dilewati.
-- ---------------------------------------------------------------------------
revoke all on table
  public.pengguna, public.shift,
  public.bahan, public.bahan_harga,
  public.produk, public.resep_versi, public.resep_baris,
  public.stok_gerakan,
  public.kas_wadah, public.kas_kategori, public.kas_gerakan, public.tutup_kasir,
  public.transaksi, public.transaksi_item
from authenticated;

revoke all on public.v_stok_bahan   from authenticated;
revoke all on public.v_saldo_kas    from authenticated;
revoke all on public.v_harga_produk from authenticated;

grant select                 on public.pengguna, public.shift, public.bahan,
                                public.bahan_harga, public.produk, public.resep_versi,
                                public.resep_baris, public.stok_gerakan, public.kas_wadah,
                                public.kas_kategori, public.kas_gerakan, public.tutup_kasir,
                                public.transaksi, public.transaksi_item
                             to authenticated;
grant insert, update         on public.pengguna, public.shift to authenticated;
grant insert, update, delete on public.bahan, public.bahan_harga, public.produk,
                                public.resep_versi, public.resep_baris,
                                public.kas_wadah to authenticated;

grant select on public.v_stok_bahan, public.v_saldo_kas, public.v_harga_produk
  to authenticated;

-- ---------------------------------------------------------------------------
-- Item A carry-forward: dua function ini ditulis sebelum aturan "revoke dari
-- anon secara eksplisit" berlaku (Task 7 dan seterusnya sudah membawanya).
-- Revoke dari PUBLIC saja TIDAK CUKUP di Supabase: api.auto_expose_new_tables
-- memberi EXECUTE ke anon/authenticated/service_role secara INDIVIDUAL lewat
-- ALTER DEFAULT PRIVILEGES, bukan lewat pseudo-role PUBLIC -- jadi revoke dari
-- PUBLIC tidak menyentuh grant anon tersebut. Ditambal di sini lewat migration
-- korektif, bukan dengan mengedit file lama, supaya riwayatnya jujur.
-- Grant authenticated dipertahankan: keduanya dipanggil oleh hitung_hpp() dan
-- klien yang sah (mis. tampilan resep/harga di UI) tetap perlu memanggilnya.
-- ---------------------------------------------------------------------------
revoke execute on function public.harga_bahan(bigint, date) from anon;
revoke execute on function public.resep_aktif(bigint, date) from anon;

-- Minor: public.nomor_transaksi() adalah SECURITY INVOKER, sehingga satu-
-- satunya pemanggil sah adalah buat_transaksi() (SECURITY DEFINER, berjalan
-- sebagai postgres -- fungsi yang dipanggilnya termasuk nomor_transaksi()
-- ikut berjalan sebagai postgres selama itu, tidak butuh grant execute milik
-- authenticated sendiri). Panggilan langsung oleh authenticated sudah gagal
-- sejak sequence public.transaksi_nomor_seq dicabut dari authenticated di
-- atas (nextval() di dalamnya akan ditolak) -- revoke execute ini menutup
-- lubang least-privilege yang tersisa, konsisten dengan alasan yang sama.
revoke execute on function public.nomor_transaksi() from authenticated;
