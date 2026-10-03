<script lang="ts">
  import { rupiah, gram } from '$lib/domain/format';
  let { data } = $props();

  const terpakai = $derived(data.lot.filter((l) => l.gelas > 0));
  const belum = $derived(data.lot.filter((l) => l.gelas === 0));

  function marginPersen(l: (typeof data.lot)[number]) {
    if (l.pendapatan === 0) return '—';
    return `${Math.round((l.laba / l.pendapatan) * 100)}%`;
  }
</script>

<svelte:head><title>Untung per lot — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div>
    <a href="/laporan" class="text-sm text-stone-500">← Laporan</a>
    <h1 class="text-xl font-bold text-stone-900">Untung per lot</h1>
    <p class="text-sm text-stone-500">
      Bisa dihitung karena tiap lot punya harga sendiri yang tidak pernah berubah.
    </p>
  </div>

  <ul class="flex flex-col gap-2">
    {#each terpakai as l (l.lot_id)}
      <li class="rounded-xl bg-white p-3 shadow-sm">
        <div class="flex items-baseline justify-between">
          <span class="font-medium text-stone-900">{l.nama}</span>
          <span class="font-semibold {l.laba >= 0 ? 'text-green-700' : 'text-red-600'}">
            {rupiah(l.laba)}
          </span>
        </div>
        <p class="text-xs text-stone-500">
          {l.gelas} gelas · omzet {rupiah(l.pendapatan)} · margin {marginPersen(l)}
        </p>
        {#if l.susut_gram > 0}
          <p class="mt-1 text-xs text-red-600">
            Susut {gram(l.susut_gram)} tidak terjual
          </p>
        {/if}
      </li>
    {/each}
  </ul>

  {#if belum.length > 0}
    <div>
      <h2 class="mb-2 text-sm font-semibold text-stone-500">Belum pernah terjual</h2>
      <ul class="flex flex-col gap-1">
        {#each belum as l (l.lot_id)}
          <li class="rounded-lg bg-white px-3 py-2 text-sm text-stone-600 shadow-sm">
            {l.nama}
            {#if l.susut_gram > 0}
              <span class="text-red-600"> · susut {gram(l.susut_gram)}</span>
            {/if}
          </li>
        {/each}
      </ul>
    </div>
  {/if}

  {#if data.lot.length === 0}
    <p class="text-stone-500">Belum ada lot bean.</p>
  {/if}
</section>
