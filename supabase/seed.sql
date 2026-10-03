-- Seed untuk uji manual lokal. Dijalankan supabase db reset setelah migration.
-- User loginable: auth.users + pengguna (peran). Password: toko1234 (bcrypt via
-- pgcrypto crypt(), kompatibel dgn verifikasi GOTRUE).
-- HANYA untuk lokal — JANGAN di-push ke remote apa adanya.

begin;

-- ---- Users ----
-- Token/text columns WAJIB non-NULL: GOTRUE memindainya sebagai string non-pointer
-- (NULL -> "Database error querying schema"). Set '' untuk text, '{}' untuk jsonb.
insert into auth.users (
  id, instance_id, aud, role, email, encrypted_password,
  email_confirmed_at, created_at, updated_at,
  raw_app_meta_data, raw_user_meta_data,
  confirmation_token, recovery_token, email_change_token_new,
  email_change, email_change_token_current, reauthentication_token,
  phone_change_token, phone, phone_change,
  is_sso_user, is_anonymous
) values
  ('11111111-1111-1111-1111-111111111111', '00000000-0000-0000-0000-000000000000',
   'authenticated', 'authenticated', 'owner@toko.local',
   crypt('toko1234', gen_salt('bf', 10)), now(), now(), now(),
   '{}'::jsonb, '{}'::jsonb,
   '', '', '',
   '', '', '',
   '', NULL, '',
   false, false),
  ('22222222-2222-2222-2222-222222222222', '00000000-0000-0000-0000-000000000000',
   'authenticated', 'authenticated', 'kasir@toko.local',
   crypt('toko1234', gen_salt('bf', 10)), now(), now(), now(),
   '{}'::jsonb, '{}'::jsonb,
   '', '', '',
   '', '', '',
   '', NULL, '',
   false, false)
on conflict (id) do nothing;

insert into public.pengguna (id, nama, peran) values
  ('11111111-1111-1111-1111-111111111111', 'Owner Toko', 'owner'),
  ('22222222-2222-2222-2222-222222222222', 'Kasir Satu', 'kasir')
on conflict (id) do update set peran = excluded.peran;

-- ---- Wadah kas ----
insert into public.kas_wadah (id, nama, jenis) overriding system value values
  (1, 'Laci',  'tunai'),
  (2, 'BCA',   'bank'),
  (3, 'GoPay', 'ewallet');

-- Saldo awal + modal awal di Laci
insert into public.kas_gerakan (wadah_id, kategori_kode, jumlah, dicatat_oleh, catatan) values
  (1, 'saldo_awal',  200000, '11111111-1111-1111-1111-111111111111', 'Saldo awal laci'),
  (1, 'modal_masuk', 5000000, '11111111-1111-1111-1111-111111111111', 'Modal awal');

-- ---- Shift terbuka (wajib sebelum transaksi) ----
insert into public.shift (id, dibuka_oleh, kas_awal) overriding system value
  values (1, '11111111-1111-1111-1111-111111111111', 200000);

-- ---- Bahan: 2 lot bean + 2 non-bean ----
insert into public.bahan (id, nama, jenis, satuan, lacak_stok, kelompok, roaster, proses, tgl_roast) overriding system value values
  (10, 'Gayo Wine Natural — Lot 1',  'bean',     'gram', true,  'Gayo Wine',  'Pak Tarno', 'natural',      current_date - 14),
  (11, 'Kenya AA — Lot 1',          'bean',     'gram', true,  'Kenya',      'Ki Njoro',  'washed',       current_date - 7),
  (20, 'Cup 12oz',                  'barang',   'pcs',  false, null,         null,        null,           null),
  (21, 'Air',                       'non_bean', 'ml',   false, null,         null,        null,           null);

-- Harga per gram (numeric 14,4) dan stok awal
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari) values
  (10, 145.0000, current_date - 14),
  (11, 180.0000, current_date - 7);

insert into public.stok_gerakan (bahan_id, jenis, jumlah, dicatat_oleh, catatan) values
  (10, 'beli', 1000, '11111111-1111-1111-1111-111111111111', 'Pembelian lot Gayo'),
  (11, 'beli', 800,  '11111111-1111-1111-1111-111111111111', 'Pembelian lot Kenya');

-- ---- Produk + resep ----
insert into public.produk (id, nama, kategori, harga_mode, harga_tetap, margin, pembulatan, biaya_lain, aktif) overriding system value values
  (100, 'V60',        'manual brew', 'turunan', null,   0.30, 1000, 0, true),
  (101, 'Kopi Susu',  'signature',   'tetap',   18000,  0.30, 1000, 0, true);

insert into public.resep_versi (id, produk_id, versi, berlaku_dari, catatan) overriding system value values
  (1000, 100, 1, current_date - 14, 'Resep awal V60'),
  (1001, 101, 1, current_date - 14, 'Resep awal Kopi Susu');

-- V60: slot bean 15g + cup 1 pcs
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah) values
  (1000, 'bean',  null, 15),
  (1000, 'tetap', 20,   1),
  -- Kopi Susu: slot bean 18g (tetap dipilih saat jual)
  (1001, 'bean',  null, 18);

commit;
