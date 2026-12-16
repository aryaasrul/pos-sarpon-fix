<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import TabKatalog from '$lib/ui/TabKatalog.svelte';
  import { rupiah } from '$lib/domain/format';

  let { data, form } = $props();
  let cari = $state('');

  const terlihat = $derived(data.buku.filter((b) =>
    `${b.judul} ${b.penulis ?? ''} ${b.isbn ?? ''}`.toLowerCase().includes(cari.trim().toLowerCase())
  ));
</script>

<svelte:head><title>Buku — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div class="entri-katalog">
    <div><p class="label-kecil">Katalog toko</p><h1 class="text-xl font-bold text-stone-900">Buku</h1><p class="keterangan-halaman">Stok dan harga buku yang dijual di kasir.</p></div>
    {#if data.owner}
      <div class="flex flex-col items-end gap-2">
        <a href="/katalog/buku/form" class="tombol-tautan">+ Tambah buku</a>
        <a href="/katalog/buku/stok-awal" class="tombol-tautan">Stok awal</a>
      </div>
    {/if}
  </div>

  <TabKatalog aktif="buku" />

  {#if data.tersimpan}<Pesan jenis="sukses">Tersimpan.</Pesan>{/if}
  {#if data.stokAwal}<Pesan jenis="sukses">Stok awal {data.stokAwal} buku tersimpan.</Pesan>{/if}
  {#if form?.pesan}<Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>{/if}

  <input type="search" bind:value={cari} placeholder="Cari judul, penulis, atau ISBN…" aria-label="Cari buku"
         class="w-full rounded-lg border border-stone-300 px-3" />

  <ul class="flex flex-col gap-3">
    {#each terlihat as b (b.bahan_id)}
      <li class="flex flex-col gap-3 rounded-xl bg-white p-4 shadow-sm {b.aktif ? '' : 'opacity-60'}">
        <div class="flex items-start justify-between gap-3">
          <div class="min-w-0">
            <strong class="block text-sm">{b.judul}</strong>
            <p class="text-xs text-stone-600">{[b.penulis, b.isbn].filter(Boolean).join(' · ') || 'Tanpa penulis dan ISBN'}</p>
            <p class="text-xs text-stone-600">Jual {rupiah(b.harga_jual)}{b.harga_beli !== null && data.owner ? ` · Beli ${rupiah(b.harga_beli)}` : ''}</p>
          </div>
          <span class="shrink-0 text-sm font-semibold {b.stok <= 0 ? 'text-red-600' : ''}">{b.aktif ? `Stok ${b.stok}` : 'Nonaktif'}</span>
        </div>
        {#if data.owner}
          <div class="flex flex-wrap gap-2">
            {#if b.aktif}<a href="/katalog/buku/beli?id={b.bahan_id}" class="tombol-tautan">Beli</a>{/if}
            <a href="/katalog/buku/form?id={b.bahan_id}" class="tombol-tautan">Ubah</a>
            <form method="POST" action="?/ubahAktif" use:enhance>
              <input type="hidden" name="buku_id" value={b.bahan_id} />
              <input type="hidden" name="aktif" value={b.aktif ? 'tidak' : 'ya'} />
              <Tombol type="submit" jenis="kedua">{b.aktif ? 'Nonaktifkan' : 'Aktifkan'}</Tombol>
            </form>
          </div>
        {/if}
      </li>
    {:else}
      <li class="keadaan-kosong">{cari ? 'Tidak ada buku yang cocok.' : 'Belum ada buku.'}</li>
    {/each}
  </ul>
</section>
