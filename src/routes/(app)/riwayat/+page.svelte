<script lang="ts">
  import { rupiah, tanggalSingkat } from '$lib/domain/format';
  let { data } = $props();
</script>

<svelte:head><title>Riwayat — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-3 p-4">
  <header><p class="label-kecil">Catatan penjualan</p><h1 class="text-xl font-bold text-stone-900">Riwayat transaksi</h1><p class="keterangan-halaman">Telusuri pesanan yang sudah dicatat beserta pembayarannya.</p></header>

  {#if data.transaksi.length === 0}
    <div class="keadaan-kosong"><strong>Belum ada transaksi</strong>Pesanan yang disimpan dari <a href="/kasir" class="underline">Kasir</a> akan muncul di sini.</div>
  {/if}

  <ul class="flex flex-col gap-2">
    {#each data.transaksi as t (t.id)}
      <li class="rounded-xl bg-white p-3 shadow-sm
                 {t.dibatalkan_pada ? 'opacity-50' : ''}">
        <div class="flex items-baseline justify-between">
          <span class="font-medium text-stone-900">{t.nomor}</span>
          <span class="font-semibold">{rupiah(t.total)}</span>
        </div>
        <p class="text-xs text-stone-500">
          {tanggalSingkat(t.terjadi_pada)} · {t.kas_wadah?.nama ?? '—'}
          {#if t.dibatalkan_pada} · <span class="text-red-600">dibatalkan</span>{/if}
        </p>
      </li>
    {/each}
  </ul>
</section>
