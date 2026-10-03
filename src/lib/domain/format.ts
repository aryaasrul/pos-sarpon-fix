const NF = new Intl.NumberFormat('id-ID');
export function hargaSatuan(n: number): string {
  return `Rp ${new Intl.NumberFormat('id-ID', { maximumFractionDigits: 4 }).format(n)}`;
}

export function rupiah(n: number): string {
  const tanda = n < 0 ? '−' : '';
  return `${tanda}Rp ${NF.format(Math.abs(Math.round(n)))}`;
}

export function gram(n: number): string {
  const tanda = n < 0 ? '−' : '';
  const abs = Math.abs(n);
  if (abs >= 1000) {
    return `${tanda}${NF.format(abs / 1000)} kg`;
  }
  return `${tanda}${NF.format(abs)} g`;
}

export function tanggalSingkat(iso: string): string {
  return new Intl.DateTimeFormat('id-ID', {
    day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Asia/Jakarta'
  }).format(new Date(iso));
}
