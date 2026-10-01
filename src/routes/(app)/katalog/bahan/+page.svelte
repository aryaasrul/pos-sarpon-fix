<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah, gram } from '$lib/domain/format';

  let { data, form } = $props();
  let bukaForm = $state(false);
</script>

<svelte:head><title>Bahan — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div class="flex items-center justify-between">
    <h1 class="text-xl font-bold text-stone-900">Bahan</h1>
    <Tombol jenis="kedua" onclick={() => (bukaForm = !bukaForm)}>
      {bukaForm ? 'Tutup' : 'Beli lot bean'}
    </Tombol>
  </div>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  {#if bukaForm}
    <form method="POST" action="?/beliBean" class="flex flex-col gap-3 rounded-xl bg-white p-4
                                                   shadow-sm" use:enhance>
      <Kolom label="Nama lot" name="nama" required placeholder="Gayo Wine Natural — Lot Juli" />
      <Kolom label="Kelompok (opsional)" name="kelompok" placeholder="Gayo Wine Natural" />
      <Kolom label="Roaster" name="roaster" />
      <Kolom label="Proses" name="proses" placeholder="natural / washed / honey" />
      <Kolom label="Tanggal roast" name="tgl_roast" type="date" />
      <Kolom label="Berat (gram)" name="gram" type="number" required placeholder="1000" />
      <Kolom label="Harga total (Rp)" name="harga_total" type="number" required
             placeholder="145000" />

      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Dibayar dari</span>
        <select name="wadah_id" class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
          {#each data.wadah as w (w.id)}<option value={w.id}>{w.nama}</option>{/each}
        </select>
      </label>

      <p class="text-xs text-stone-500">
        Harga per gram dihitung sistem. Pembelian ini sekaligus menambah stok
        dan mengurangi kas.
      </p>

      <Tombol type="submit">Simpan pembelian</Tombol>
    </form>
  {/if}

  <h2 class="mt-2 font-semibold text-stone-700">Lot bean</h2>
  <ul class="flex flex-col gap-2">
    {#each data.lot as l (l.id)}
      <li class="rounded-xl bg-white p-3 shadow-sm">
        <div class="flex items-baseline justify-between">
          <span class="font-medium text-stone-900">{l.nama}</span>
          <span class="{l.stok < 0 ? 'text-red-600' : 'text-stone-600'} text-sm">
            {gram(l.stok)}
          </span>
        </div>
        <p class="text-xs text-stone-500">
          {l.roaster ?? '—'} · {l.proses ?? '—'} ·
          {l.harga_satuan ? `${rupiah(l.harga_satuan * 1000)}/kg` : 'harga belum diisi'}
        </p>
      </li>
    {/each}
  </ul>

  <h2 class="mt-2 font-semibold text-stone-700">Bahan non-bean</h2>
  <ul class="flex flex-col gap-2">
    {#each data.nonBean as b (b.id)}
      <li class="rounded-xl bg-white p-3 text-sm shadow-sm">
        <span class="font-medium text-stone-900">{b.nama}</span>
        <span class="text-stone-500"> · per {b.satuan}</span>
      </li>
    {/each}
  </ul>
</section>
