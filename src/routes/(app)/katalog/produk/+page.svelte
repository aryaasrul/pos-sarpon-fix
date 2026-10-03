<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah } from '$lib/domain/format';

  let { data, form } = $props();
  let bukaForm = $state(false);
  let mode = $state<'turunan' | 'tetap'>('turunan');
</script>

<svelte:head><title>Produk — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div class="entri-katalog">
    <div><p class="label-kecil">Katalog toko</p><h1 class="text-xl font-bold text-stone-900">Produk</h1><p class="keterangan-halaman">Kelola menu, harga, dan resep di satu tempat.</p></div>
    <div class="flex gap-2">
      <Tombol jenis={bukaForm ? 'kedua' : 'utama'} onclick={() => (bukaForm = !bukaForm)} aria-expanded={bukaForm}>
        {bukaForm ? 'Batal tambah produk' : '+ Tambah produk'}
      </Tombol>
    </div>
  </div>

  <nav class="tab-katalog" aria-label="Jenis katalog"><a href="/katalog/produk" aria-current="page">Produk</a><a href="/katalog/bahan">Bahan & bean</a></nav>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  {#if bukaForm}
    <form method="POST" action="?/simpan" class="formulir-katalog flex flex-col gap-3 rounded-xl bg-white p-4
                                                 shadow-sm" use:enhance>
      <Kolom label="Nama" name="nama" required />
      <Kolom label="Kategori" name="kategori" required placeholder="manual brew" />

      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Penentuan harga</span>
        <select name="harga_mode" bind:value={mode}
                class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
          <option value="turunan">Turunan dari HPP (kopi)</option>
          <option value="tetap">Harga tetap (buku)</option>
        </select>
      </label>

      {#if mode === 'tetap'}
        <Kolom label="Harga tetap (Rp)" name="harga_tetap" type="number" required />
      {:else}
        <Kolom label="Margin" name="margin" type="number" step="0.01" value="0.3" />
        <Kolom label="Pembulatan (Rp)" name="pembulatan" type="number" value="1000" />
        <Kolom label="Biaya lain per porsi (Rp)" name="biaya_lain" type="number" value="0" />
      {/if}

      <div class="aksi-form"><Tombol jenis="kedua" onclick={() => bukaForm = false}>Batal</Tombol><Tombol type="submit">Simpan produk</Tombol></div>
    </form>
  {/if}

  <ul class="flex flex-col gap-2">
    {#each data.produk as p (p.id)}
      <li class="flex items-center justify-between rounded-xl bg-white p-3 shadow-sm">
        <div>
          <p class="font-medium text-stone-900">{p.nama}</p>
          <p class="text-xs text-stone-500">
            {p.kategori} ·
            {p.harga_mode === 'tetap' ? rupiah(p.harga_tetap ?? 0) : `margin ${p.margin * 100}%`}
          </p>
        </div>
        <a href="/katalog/produk/{p.id}/resep"
           class="shrink-0 rounded-lg border border-stone-300 bg-white px-3 py-3 text-sm font-medium">Atur resep</a>
      </li>
    {:else}
      <li class="keadaan-kosong"><strong>Mulai susun menu toko</strong>Tekan Tambah untuk membuat produk pertamamu.</li>
    {/each}
  </ul>
</section>
