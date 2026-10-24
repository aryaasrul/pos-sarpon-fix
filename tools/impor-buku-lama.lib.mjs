/** Parser CSV sederhana (RFC 4180). Tanpa dependency. */
export function parseCsv(teks) {
  const baris = [];
  let sel = '';
  let kini = [];
  let kutip = false;
  for (let i = 0; i < teks.length; i++) {
    const c = teks[i];
    if (kutip) {
      if (c === '"' && teks[i + 1] === '"') { sel += '"'; i++; }
      else if (c === '"') kutip = false;
      else sel += c;
    } else if (c === '"') kutip = true;
    else if (c === ',') { kini.push(sel); sel = ''; }
    else if (c === '\n' || c === '\r') {
      if (c === '\r' && teks[i + 1] === '\n') i++;
      kini.push(sel); sel = '';
      if (kini.some((x) => x !== '')) baris.push(kini);
      kini = [];
    } else sel += c;
  }
  kini.push(sel);
  if (kini.some((x) => x !== '')) baris.push(kini);
  const [kepala = [], ...isi] = baris;
  return isi.map((r) => Object.fromEntries(kepala.map((k, i) => [k.trim(), r[i] ?? ''])));
}

/** Memetakan baris tabel `books` lama ke input simpan_buku. */
export function siapkanBuku(baris) {
  const buku = [];
  const peringatan = [];
  const isbnTerpakai = new Set();
  const judulTerpakai = new Set();
  baris.forEach((b, i) => {
    const no = i + 2; // baris 1 adalah header
    const judul = String(b.title ?? '').trim();
    if (!judul) { peringatan.push(`baris ${no}: judul kosong, dilewati`); return; }
    const hargaBeli = Number(String(b.purchase_price ?? '').trim() === '' ? NaN : b.purchase_price);
    const hargaJual = Number(String(b.selling_price ?? '').trim() === '' ? NaN : b.selling_price);
    if (!Number.isFinite(hargaBeli) || hargaBeli < 0 || !Number.isFinite(hargaJual) || hargaJual < 0) {
      peringatan.push(`baris ${no}: harga tidak valid untuk "${judul}", dilewati`); return;
    }
    const isbn = String(b.isbn ?? '').trim() || null;
    const kunciJudul = judul.toLowerCase();
    if (isbn) {
      if (isbnTerpakai.has(isbn)) { peringatan.push(`baris ${no}: ISBN ganda ${isbn} ("${judul}"), dilewati`); return; }
      isbnTerpakai.add(isbn);
    } else if (judulTerpakai.has(kunciJudul)) {
      // Judul hanya jadi kunci duplikat bila baris tidak punya ISBN sendiri (ISBN beda = edisi beda).
      peringatan.push(`baris ${no}: judul ganda "${judul}", dilewati`); return;
    }
    judulTerpakai.add(kunciJudul);
    if (hargaBeli === 0) peringatan.push(`baris ${no}: harga beli 0 untuk "${judul}" (HPP 0)`);
    buku.push({ judul, penulis: String(b.author ?? '').trim() || null, isbn, hargaBeli, hargaJual });
  });
  return { buku, peringatan };
}
