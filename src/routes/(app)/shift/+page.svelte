<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah, tanggalSingkat } from '$lib/domain/format';

  let { data, form } = $props();
</script>

<svelte:head><title>Shift — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <header><p class="label-kecil">Hari kerja</p><h1 class="text-xl font-bold text-stone-900">Shift kasir</h1><p class="keterangan-halaman">Buka shift sebelum menerima pesanan dan tutup saat selesai bekerja.</p></header>

  {#if form?.pesan}<Pesan jenis={form.pesan.includes('Gagal') ? 'galat' : 'sukses'}>
    {form.pesan}
  </Pesan>{/if}

  {#if data.shift}
    <div class="rounded-xl bg-white p-4 shadow-sm">
      <p class="text-sm text-stone-500">Dibuka {tanggalSingkat(data.shift.dibuka_pada)}</p>
      <p class="mt-1 text-lg font-semibold">Kas awal {rupiah(data.shift.kas_awal)}</p>
    </div>

    <form method="POST" action="?/tutup" use:enhance>
      <input type="hidden" name="id" value={data.shift.id} />
      <Tombol type="submit" jenis="bahaya">Tutup shift</Tombol>
    </form>
  {:else}
    <form method="POST" action="?/buka" class="flex flex-col gap-4" use:enhance>
      <Kolom label="Kas awal di laci" name="kas_awal" type="number" required value="0" />
      <Tombol type="submit">Buka shift</Tombol>
    </form>
  {/if}
</section>
