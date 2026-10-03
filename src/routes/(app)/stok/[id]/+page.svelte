<script lang="ts">
  import { gram, tanggalSingkat } from '$lib/domain/format';
  let { data } = $props();

  const label: Record<string, string> = {
    awal: 'Saldo awal', beli: 'Pembelian', jual: 'Terjual',
    opname: 'Opname', koreksi: 'Koreksi', waste: 'Waste', sample: 'Sample'
  };

  const warna: Record<string, string> = {
    awal: 'text-stone-600', beli: 'text-green-700', jual: 'text-stone-600',
    opname: 'text-amber-700', koreksi: 'text-amber-700',
    waste: 'text-red-600', sample: 'text-red-600'
  };

  function jumlahTeks(n: number) {
    const teks = data.bahan.satuan === 'gram' ? gram(Math.abs(n)) : `${Math.abs(n)} ${data.bahan.satuan}`;
    return `${n > 0 ? '+' : '−'}${teks}`;
  }
</script>

<svelte:head><title>{data.bahan.nama} — Stok</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div>
    <a href="/stok" class="text-sm text-stone-500">← Stok</a>
    <h1 class="text-xl font-bold text-stone-900">{data.bahan.nama}</h1>
    <p class="text-sm text-stone-500">
      {data.bahan.roaster ?? '—'} · {data.bahan.proses ?? '—'}
      {#if data.bahan.tgl_roast} · roast {tanggalSingkat(data.bahan.tgl_roast)}{/if}
    </p>
    <p class="mt-1 text-lg font-semibold {data.sisa < 0 ? 'text-red-600' : ''}">
      Sisa {data.bahan.satuan === 'gram' ? gram(data.sisa) : `${data.sisa} ${data.bahan.satuan}`}
    </p>
  </div>

  <ul class="flex flex-col gap-1">
    {#each data.gerakan as g (g.id)}
      <li class="flex items-baseline justify-between rounded-lg bg-white px-3 py-2 shadow-sm">
        <div>
          <span class="text-sm font-medium {warna[g.jenis] ?? 'text-stone-600'}">
            {label[g.jenis] ?? g.jenis}
          </span>
          <span class="ml-2 text-xs text-stone-400">{tanggalSingkat(g.terjadi_pada)}</span>
          {#if g.catatan}
            <p class="text-xs text-stone-500">{g.catatan}</p>
          {/if}
        </div>
        <span class="font-medium {g.jumlah > 0 ? 'text-green-700' : 'text-stone-900'}">
          {jumlahTeks(g.jumlah)}
        </span>
      </li>
    {/each}
  </ul>

  {#if data.gerakan.length === 0}
    <p class="text-stone-500">Belum ada gerakan.</p>
  {/if}
</section>
