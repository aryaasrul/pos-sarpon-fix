import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { ikon } from './ikon-data';

function daftarSvelte(folder: string): string[] {
  return readdirSync(folder).flatMap((nama) => {
    const jalur = join(folder, nama);
    if (statSync(jalur).isDirectory()) return daftarSvelte(jalur);
    return jalur.endsWith('.svelte') ? [jalur] : [];
  });
}

/** Nama ikon dari `<Ikon nama="x"`, string di dalam `<Ikon nama={...}`, dan `ikon: 'x'`. */
function kumpulkanNamaIkon(folder: string): Set<string> {
  const hasil = new Set<string>();
  for (const file of daftarSvelte(folder)) {
    const isi = readFileSync(file, 'utf8');
    for (const m of isi.matchAll(/<Ikon\s+nama="([^"]+)"/g)) hasil.add(m[1]);
    for (const m of isi.matchAll(/<Ikon\s+nama=\{([^}]*)\}/g)) {
      // String setelah === / !== adalah pembanding, bukan nama ikon.
      for (const s of m[1].matchAll(/(===|!==)?\s*'([^']*)'/g)) if (!s[1]) hasil.add(s[2]);
    }
    for (const m of isi.matchAll(/\bikon:\s*'([^']+)'/g)) hasil.add(m[1]);
  }
  return hasil;
}

describe('ikon-data', () => {
  it('setiap nama ikon yang dipakai ada di ikon-data', () => {
    const dipakai = kumpulkanNamaIkon('src');
    expect(dipakai.size).toBeGreaterThanOrEqual(10);
    expect([...dipakai].filter((n) => !(n in ikon))).toEqual([]);
  });

  it('setiap ikon punya minimal satu elemen gambar', () => {
    for (const [nama, node] of Object.entries(ikon)) expect(node.length, nama).toBeGreaterThan(0);
  });
});
