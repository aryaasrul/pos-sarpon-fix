<script lang="ts">
  import { rupiah, tanggalSingkat } from '$lib/domain/format';
  let { data } = $props();
</script>

<svelte:head><title>Riwayat — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-3 p-4">
  <h1 class="text-xl font-bold text-stone-900">Riwayat</h1>

  {#if data.transaksi.length === 0}
    <p class="text-stone-500">Belum ada transaksi.</p>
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
