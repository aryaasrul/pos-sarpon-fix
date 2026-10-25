import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { parse } from 'devalue';

const origin = 'http://127.0.0.1:5173';
const env = readFileSync(new URL('../.env.local', import.meta.url), 'utf8');
assert.match(env, /PUBLIC_SUPABASE_URL=['"]?http:\/\/(127\.0\.0\.1|localhost):54321/);
const container = 'supabase_db_website-toko-V2-main';
function sql(query) {
  return execFileSync('docker', ['exec', container, 'psql', '-U', 'postgres', '-d', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1', '-c', query], { encoding: 'utf8' }).trim();
}
function session() {
  const cookies = new Map();
  return async (path, fields) => {
    const headers = { cookie: [...cookies].map(([k, v]) => `${k}=${v}`).join('; ') };
    const options = { headers, redirect: 'manual' };
    if (fields) {
      Object.assign(headers, { origin, accept: 'application/json', 'x-sveltekit-action': 'true' });
      Object.assign(options, { method: 'POST', body: new URLSearchParams(fields) });
    }
    const response = await fetch(origin + path, options);
    for (const cookie of response.headers.getSetCookie()) {
      const pair = cookie.split(';')[0];
      const at = pair.indexOf('=');
      cookies.set(pair.slice(0, at), pair.slice(at + 1));
    }
    const text = await response.text();
    let result;
    if (fields && text.startsWith('{')) {
      result = JSON.parse(text);
      if (typeof result.data === 'string') result.data = parse(result.data);
    }
    return { status: response.status, location: response.headers.get('location'), text, result };
  };
}
const owner = session();
const kasir = session();
const checks = [];
function check(name, condition) { assert.ok(condition, name); checks.push(name); }
const wadah = 800000000 + Math.floor(Math.random() * 1000000);
const key = randomUUID();
let originalShift;
let testShift;
let transaction;
let createdWadah = false;
const stock = () => Number(sql('select stok from public.v_stok_bahan where id=11'));
try {
  check('Anonymous redirects to login', (await session()('/kasir')).location === '/masuk');
  check('Owner login', (await owner('/masuk', { email: 'owner@toko.local', sandi: 'toko1234' })).result?.type === 'redirect');
  check('Kasir login', (await kasir('/masuk', { email: 'kasir@toko.local', sandi: 'toko1234' })).result?.type === 'redirect');
  for (const path of ['/kasir', '/riwayat', '/shift', '/stok', '/kas', '/kas/tutup', '/laporan', '/laporan/lot']) {
    const response = await owner(path);
    check(`Owner page ${path}`, response.status === 200);
  }
  check('Kasir cannot read owner report', (await kasir('/laporan')).status === 403);
  check('Kasir history hides cancellation form', !(await kasir('/riwayat')).text.includes('Konfirmasi pembatalan'));
  originalShift = Number(sql('select id from public.shift where ditutup_pada is null')) || null;
  if (originalShift) {
    check('Close existing local shift for isolated lifecycle', (await owner('/shift?/tutup', { id: String(originalShift) })).result?.type === 'success');
  }
  check('Open shift through HTTP action', (await owner('/shift?/buka', { kas_awal: '0' })).result?.type === 'success');
  testShift = Number(sql('select id from public.shift where ditutup_pada is null'));
  assert.ok(testShift);
  sql(`insert into public.kas_wadah(id,nama,jenis) overriding system value values (${wadah},'HTTP audit ${wadah}','tunai')`);
  createdWadah = true;
  const beforeStock = stock();
  const fields = { items: JSON.stringify([{ produk_id: 101, bahan_bean_id: 11, qty: 1 }]), wadah_id: String(wadah), kunci_idempotensi: key };
  const sale = await kasir('/kasir?/simpan', fields);
  check('Sale through kasir HTTP action', sale.result?.data?.berhasil === true);
  transaction = Number(sql(`select id from public.transaksi where client_request_id='${key}'`));
  check('Stock decremented once', stock() === beforeStock - 18);
  // Mengabaikan respons pertama mensimulasikan caller kehilangan hasil.
  const retry = await kasir('/kasir?/simpan', fields);
  check('Retry same snapshot succeeds', retry.result?.data?.berhasil === true);
  check('Retry creates no duplicate transaction', sql(`select count(*) from public.transaksi where client_request_id='${key}'`) === '1');
  check('Retry does not decrement stock twice', stock() === beforeStock - 18);
  check('One cash sale movement', sql(`select count(*) from public.kas_gerakan where ref_tabel='transaksi' and ref_id=${transaction}`) === '1');
  const cancel = { transaksi_id: String(transaction), alasan: 'Uji integrasi HTTP lokal', konfirmasi: 'ya' };
  check('Kasir cancellation rejected', (await kasir('/riwayat?/batalkan', cancel)).result?.status === 403);
  check('Owner cancellation succeeds', (await owner('/riwayat?/batalkan', cancel)).result?.data?.berhasil === true);
  check('Cancellation restores stock', stock() === beforeStock);
  check('Cancellation restores cash', Number(sql(`select coalesce(sum(jumlah),0) from public.kas_gerakan where wadah_id=${wadah}`)) === 0);
  check('Repeated cancellation rejected', (await owner('/riwayat?/batalkan', cancel)).result?.type === 'failure');
  check('Owner history shows cancelled transaction', (await owner('/riwayat')).text.includes('dibatalkan'));
  const close = await owner('/kas/tutup', { wadah_id: String(wadah), saldo_fisik: '0', catatan: 'Uji integrasi HTTP lokal' });
  check('Cash reconciliation succeeds', close.result?.data?.berhasil === true);
  check('Cash reconciliation has zero difference', Number(sql(`select selisih from public.tutup_kasir where wadah_id=${wadah}`)) === 0);
  check('Report after cancellation loads', (await owner('/laporan')).status === 200);
  check('Close test shift', (await owner('/shift?/tutup', { id: String(testShift) })).result?.type === 'success');
  console.log(JSON.stringify({ passed: checks.length, checks, transaction, wadah, browserTest: false }, null, 2));
} catch (error) {
  console.error(JSON.stringify({ passed: checks.length, checks, failed: error.message }, null, 2));
  process.exitCode = 1;
} finally {
  if (transaction && sql(`select dibatalkan_pada is not null from public.transaksi where id=${transaction}`) === 'f') {
    await owner('/riwayat?/batalkan', { transaksi_id: String(transaction), alasan: 'Pemulihan uji HTTP lokal', konfirmasi: 'ya' });
  }
  if (testShift) sql(`update public.shift set ditutup_pada=coalesce(ditutup_pada,now()),ditutup_oleh='11111111-1111-1111-1111-111111111111' where id=${testShift}`);
  if (originalShift) sql(`update public.shift set ditutup_pada=null,ditutup_oleh=null where id=${originalShift}`);
  // Catatan audit lokal dipertahankan; saldo dan stok dikembalikan lewat RPC pembatalan.
  if (createdWadah) console.log(`Audit ledger retained in local wadah ${wadah}; original open shift restored.`);
}
