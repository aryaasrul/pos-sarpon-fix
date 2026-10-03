<script lang="ts">
  let { nama, ukuran = 20 }: { nama: string; ukuran?: number } = $props();
  const jalur: Record<string, string> = {
    kasir: 'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z',
    kas: 'M3 6h18v14H3z M3 6l14-3v3 M16 11h5v5h-5z',
    katalog: 'M4 4h7v16H4z M13 4h7v16h-7z M7 8h1 M16 8h1',
    stok: 'M3 7l9-4 9 4v10l-9 4-9-4z M3 7l9 4 9-4 M12 11v10',
    riwayat: 'M4 5v5h5 M4 10a8 8 0 1 1 0 5 M12 7v5l3 2',
    laporan: 'M4 3v18h17 M8 16v-5 M13 16V7 M18 16V4',
    shift: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18 M12 7v5l4 2',
    cari: 'M10 3a7 7 0 1 0 0 14 7 7 0 0 0 0-14 M15 15l6 6',
    tas: 'M5 7h14l1 14H4z M8 7V6a4 4 0 0 1 8 0v1',
    panah: 'M5 12h14 M13 6l6 6-6 6',
    kopi: 'M4 8h12v6a6 6 0 0 1-12 0z M16 8h2a3 3 0 0 1 0 6h-2 M3 21h16 M7 2v2 M12 2v2'
  };
</script>

<svg width={ukuran} height={ukuran} viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
  <path d={jalur[nama] ?? jalur.kasir} />
</svg>
