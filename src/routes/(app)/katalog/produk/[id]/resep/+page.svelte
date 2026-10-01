<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import type { BarisResep } from '$lib/services/resep';

  let { data, form } = $props();
  let baris = $state<BarisResep[]>(data.resep?.baris ?? []);

  const muatan = $derived(JSON.stringify(
    baris.map((b) => ({
      peran: b.peran,
      bahan_id: b.peran === 'bean' ? null : b.bahan_id,
      jumlah: Number(b.jumlah)
    }))
  ));

  const adaSlotBean = $derived(baris.some((b) => b.peran === 'bean'));
</script>

<svelte:head><title>Resep {data.produk.nama} — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div>
    <a href="/katalog/produk" class="text-sm text-stone-500">← Produk</a>
    <h1 class="text-xl font-bold text-stone-900">Resep {data.produk.nama}</h1>
    <p class="text-sm text-stone-500">
      {data.resep ? `Versi aktif: ${data.resep.versi}` : 'Belum punya resep'}
    </p>
  </div>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  <ul class="flex flex-col gap-2">
    {#each baris as b, i (i)}
      <li class="flex items-center gap-2 rounded-xl bg-white p-3 shadow-sm">
        {#if b.peran === 'bean'}
          <span class="flex-1 font-medium text-stone-900">Slot bean (dipilih saat jual)</span>
        {:else}
          <select
            bind:value={b.bahan_id}
            class="flex-1 rounded-lg border border-stone-300 px-2 py-1.5 text-sm"
          >
            {#each data.bahan as bh (bh.id)}
              <option value={bh.id}>{bh.nama} ({bh.satuan})</option>
            {/each}
          </select>
        {/if}
        <input
          type="number" step="0.001" bind:value={b.jumlah}
          class="w-24 rounded-lg border border-stone-300 px-2 py-1.5 text-sm"
        />
        <button
          type="button" aria-label="Hapus baris"
          class="rounded-lg bg-red-50 px-2 py-1.5 text-sm text-red-600"
          onclick={() => (baris = baris.filter((_, j) => j !== i))}
        >Hapus</button>
      </li>
    {/each}
  </ul>

  <div class="flex gap-2">
    <Tombol
      jenis="kedua"
      disabled={adaSlotBean}
      onclick={() => (baris = [...baris, { peran: 'bean', bahan_id: null, jumlah: 15 }])}
    >+ Slot bean</Tombol>
    <Tombol
      jenis="kedua"
      onclick={() => (baris = [...baris,
        { peran: 'tetap', bahan_id: data.bahan[0]?.id ?? null, jumlah: 1 }])}
    >+ Bahan</Tombol>
  </div>

  <form method="POST" class="flex flex-col gap-3" use:enhance>
    <input type="hidden" name="baris" value={muatan} />
    <Kolom label="Catatan perubahan" name="catatan" placeholder="Takaran dinaikkan jadi 16g" />
    <p class="text-xs text-stone-500">
      Menyimpan akan membuat versi baru. Versi lama tetap tersimpan sebagai riwayat.
    </p>
    <Tombol type="submit">Simpan sebagai versi baru</Tombol>
  </form>
</section>
