<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';

  let { data, form } = $props();
</script>

<svelte:head><title>Varian bean — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div>
    <a href="/katalog/bahan" class="tombol-tautan">← Bahan & bean</a>
    <h1 class="mt-2 text-xl font-bold text-stone-900">Varian bean</h1>
    <p class="keterangan-halaman">
      Varian adalah nama bean yang dipakai ulang setiap kali membeli lot baru. Menu kopi memilih
      varian mana yang boleh dipakai di halaman resepnya.
    </p>
  </div>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  <form id="form-varian-baru" method="POST" class="formulir-katalog flex flex-col gap-3 rounded-xl bg-white p-4 shadow-sm" use:enhance>
    <h2 class="font-semibold">Tambah varian</h2>
    <Kolom label="Nama varian" name="nama" required placeholder="Reguler / Seasonal / Filter" />
    <p class="text-xs text-stone-500">Varian adalah jenis bean yang dipakai menu. Lot (bean yang dibeli) dimasukkan ke salah satu varian.</p>
    <input type="hidden" name="jenis" value="lainnya" />
    <input type="hidden" name="aktif" value="on" />
    <div class="aksi-form"><Tombol type="submit">Simpan varian</Tombol></div>
  </form>

  <h2 class="mt-2 font-semibold text-stone-700">Daftar varian</h2>
  {#if data.varian.length === 0}
    <p class="keterangan-halaman">Belum ada varian.</p>
  {/if}
  <ul class="flex flex-col gap-2">
    {#each data.varian as v (v.id)}
      <li class="rounded-xl bg-white p-3 shadow-sm">
        <form method="POST" class="flex flex-col gap-2" use:enhance={() => async ({ update }) => update({ reset: false })}>
          <input type="hidden" name="id" value={v.id} />
          <Kolom label="Nama" name="nama" required value={v.nama} />
          <div class="flex items-end gap-3">
            <input type="hidden" name="jenis" value={v.jenis} />
            <label class="flex items-center gap-2 pb-3 text-sm text-stone-700">
              <input type="checkbox" name="aktif" checked={v.aktif} /> Aktif
            </label>
          </div>
          {#if !v.aktif}
            <p class="text-xs text-stone-500">Nonaktif: tidak bisa dipilih untuk lot atau menu baru. Lot yang ada tetap bisa dijual sampai habis.</p>
          {/if}
          <div class="aksi-form"><Tombol jenis="kedua" type="submit">Simpan perubahan</Tombol></div>
        </form>
      </li>
    {/each}
  </ul>
</section>
