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
  .shift-dashboard { display: flex; align-items: center; justify-content: space-between; gap: 12px; background: #e8e8e8; border-radius: 10px; padding: 16px; }
  .menu-dashboard { display: grid; gap: 12px; }
  .menu-dashboard a { background: white; border-radius: 10px; padding: 18px; box-shadow: 0 2px 5px #0000000f; }
  strong, span { display: block; }
  strong { font-size: 15px; font-weight: 600; }
  span { font-size: 13px; color: #666; margin-top: 6px; }
  @media (min-width: 520px) { .menu-dashboard { grid-template-columns: 1fr 1fr; } }
</style>
