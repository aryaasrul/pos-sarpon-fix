// Impor sekali jalan buku dari ekspor CSV tabel `books` aplikasi lama.
//
//   IMPOR_EMAIL=... IMPOR_PASSWORD=... \
//   node --env-file=.env.local tools/impor-buku-lama.mjs books.csv [--terapkan] [--yakin-host=<host>]
//
// Host tujuan (dari PUBLIC_SUPABASE_URL) dicetak sebelum login. Untuk --terapkan ke host
// selain localhost/127.0.0.1/[::1] wajib --yakin-host=<host> yang sama persis dengan host cetakan.
// Tanpa --terapkan hanya melaporkan (dry-run). Kredensial owner dibaca dari
// environment shell, tidak pernah dari file. Stok awal TIDAK diimpor: isi lewat
// opname setelah hitung fisik. Buku dengan ISBN atau judul yang sudah ada dilewati,
// jadi aman dijalankan ulang.
import { readFileSync } from 'node:fs';
import { createClient } from '@supabase/supabase-js';
import { parseCsv, siapkanBuku } from './impor-buku-lama.lib.mjs';

const [berkas, ...bendera] = process.argv.slice(2);
const terapkan = bendera.includes('--terapkan');
const yakinHost = bendera.find((b) => b.startsWith('--yakin-host='))?.slice('--yakin-host='.length);
if (!berkas) { console.error('Pemakaian: node --env-file=.env.local tools/impor-buku-lama.mjs books.csv [--terapkan] [--yakin-host=<host>]'); process.exit(2); }

const { PUBLIC_SUPABASE_URL: url, PUBLIC_SUPABASE_ANON_KEY: kunci, IMPOR_EMAIL: email, IMPOR_PASSWORD: sandi } = process.env;
if (!url || !kunci || !email || !sandi) { console.error('Butuh PUBLIC_SUPABASE_URL, PUBLIC_SUPABASE_ANON_KEY, IMPOR_EMAIL, IMPOR_PASSWORD.'); process.exit(2); }

let host;
try { host = new URL(url).host; } catch { console.error('PUBLIC_SUPABASE_URL tidak valid.'); process.exit(2); }
console.log(`Host tujuan: ${host}`);
const lokal = ['localhost', '127.0.0.1', '[::1]'].includes(new URL(url).hostname);
if (terapkan && !lokal && yakinHost !== host) {
  console.error(`Host ${host} bukan lokal. Untuk menulis ke sana tambahkan --yakin-host=${host}. Tidak ada yang ditulis.`);
  process.exit(2);
}

const { buku, peringatan } = siapkanBuku(parseCsv(readFileSync(berkas, 'utf8')));

const db = createClient(url, kunci, { auth: { persistSession: false } });
const masuk = await db.auth.signInWithPassword({ email, password: sandi });
if (masuk.error) { console.error('Login gagal:', masuk.error.message); process.exit(1); }

const ada = await db.from('v_buku').select('judul, isbn');
if (ada.error) { console.error('Gagal membaca buku yang ada:', ada.error.message); process.exit(1); }
const isbnAda = new Set(ada.data.map((b) => b.isbn).filter(Boolean));
const judulAda = new Set(ada.data.map((b) => b.judul.trim().toLowerCase()));

const baru = []; const dilewati = [];
for (const b of buku) {
  // ISBN ada: hanya cocok ISBN yang menentukan. Tanpa ISBN: cocok judul menentukan.
  const sudahAda = b.isbn ? isbnAda.has(b.isbn) : judulAda.has(b.judul.toLowerCase());
  (sudahAda ? dilewati : baru).push(b);
}

console.log(`Dibaca ${buku.length} buku valid dari ${berkas} (host ${host}).`);
console.log(`Akan dibuat: ${baru.length}. Sudah ada (dilewati): ${dilewati.length}.`);
for (const p of peringatan) console.log('  PERINGATAN', p);

if (!terapkan) { console.log('\nDry-run: tidak ada yang ditulis. Tambahkan --terapkan untuk menulis.'); process.exit(0); }

let dibuat = 0; const gagal = [];
for (const b of baru) {
  const { error } = await db.rpc('simpan_buku', {
    p_judul: b.judul, p_penulis: b.penulis, p_isbn: b.isbn,
    p_harga_beli: b.hargaBeli, p_harga_jual: b.hargaJual, p_buku_id: null, p_aktif: null
  });
  if (error) gagal.push(`${b.judul}: ${error.message}`); else dibuat++;
}
console.log(`\nSelesai. Dibuat ${dibuat}, gagal ${gagal.length}.`);
for (const g of gagal) console.log('  GAGAL', g);
console.log('Stok awal belum diisi: lakukan opname setelah hitung fisik.');
process.exit(gagal.length ? 1 : 0);
