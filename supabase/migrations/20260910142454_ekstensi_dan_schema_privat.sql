-- Ekstensi pgtap dipakai hanya oleh test; ditempatkan di schema extensions
-- agar tidak mengotori public.
create extension if not exists pgtap with schema extensions;

-- Schema privat menampung helper SECURITY DEFINER.
-- Tidak diletakkan di public karena Postgres memberi EXECUTE ke PUBLIC
-- untuk setiap function baru, sehingga function SECURITY DEFINER di public
-- menjadi endpoint yang bisa dipanggil anon maupun authenticated.
create schema if not exists privat;

revoke all on schema privat from public;
revoke all on schema privat from anon;
revoke all on schema privat from authenticated;
