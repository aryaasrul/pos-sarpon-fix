<script lang="ts">
  let { data } = $props();
  import { tanggalSingkat } from '$lib/domain/format';
</script>

<svelte:head><title>Dashboard — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <h1>Dashboard</h1>
  <div class="shift-dashboard"><div><strong>{data.shift ? 'Shift sedang terbuka' : 'Belum ada shift terbuka'}</strong><span>{data.shift ? `Dibuka ${tanggalSingkat(data.shift.dibuka_pada)}` : 'Buka shift untuk mulai menerima pesanan.'}</span></div><a href="/shift" class="tombol-tautan">{data.shift ? 'Kelola shift' : 'Buka shift'}</a></div>
  <h2 class="font-semibold">Operasional</h2>
  <div class="menu-dashboard">
    <a href="/stok"><strong>Stok bahan</strong><span>Cek stok, opname, waste, dan sample</span></a>
    <a href="/riwayat"><strong>Riwayat transaksi</strong><span>Lihat pesanan yang sudah dicatat</span></a>
  </div>
</section>

<style>
  .shift-dashboard {
    display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 16px;
    background: var(--mustard); border: var(--garis); box-shadow: 5px 5px 0 0 var(--tinta);
  }
  .menu-dashboard { display: grid; gap: 14px; }
  .menu-dashboard a {
    display: block; padding: 18px; background: var(--putih); border: var(--garis); box-shadow: var(--bayangan);
    transition: transform var(--cepat) var(--ease), box-shadow var(--cepat) var(--ease), background-color var(--cepat) var(--ease);
  }
  @media (hover: hover) { .menu-dashboard a:hover { transform: translate(-2px, -2px); box-shadow: var(--bayangan-naik); background: var(--kertas); } }
  .menu-dashboard a:active { transform: translate(3px, 3px); box-shadow: var(--bayangan-tekan); transition-duration: 90ms; }
  strong, span { display: block; }
  strong { font-size: 17px; font-weight: 800; }
  span { font-family: var(--mono); font-size: 11px; font-weight: 700; text-transform: uppercase; color: var(--kopi); margin-top: 6px; line-height: 1.5; }
  .shift-dashboard span { color: var(--tinta); }
  @media (min-width: 520px) { .menu-dashboard { grid-template-columns: 1fr 1fr; } }
</style>
