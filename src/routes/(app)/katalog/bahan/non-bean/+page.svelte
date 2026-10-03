<script lang="ts">
  import { enhance } from '$app/forms';
  import { page } from '$app/state';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { hargaSatuan, tanggalSingkat } from '$lib/domain/format';
  let { data, form } = $props();
  let mengirim = $state(false);
</script>

<svelte:head><title>Bahan non-bean — Toko Terang</title></svelte:head>
<section class="flex flex-col gap-4">
  <a href="/katalog/bahan" class="text-sm text-stone-500">← Katalog bahan</a>
  <h1>Bahan non-bean</h1>
  <p class="text-sm text-stone-600">Susu, gula, sirup, dan bahan tambahan resep. Harga dicatat per gram, ml, atau pcs; stok tidak dilacak.</p>
  {#if page.url.searchParams.has('tersimpan')}<Pesan jenis="sukses">Bahan tersimpan. Harga otomatis digunakan untuk HPP resep.</Pesan>{/if}
  {#if form?.pesan}<Pesan>{form.pesan}</Pesan>{/if}
  {#if data.owner}
  <form method="POST" class="formulir-katalog flex flex-col gap-4 rounded-xl bg-white" use:enhance={() => { mengirim = true; return async ({ update }) => { try { await update(); } finally { mengirim = false; } }; }}>
    <h2 class="font-semibold">{data.dipilih ? `Ubah ${data.dipilih.nama}` : 'Tambah bahan baru'}</h2>
    <input type="hidden" name="id" value={data.dipilih?.id ?? ''} />
    {#key `${data.dipilih?.id ?? 'baru'}-${form?.nilai?.nama ?? ''}`}
    <Kolom label="Nama bahan" name="nama" required value={form?.nilai?.nama ?? data.dipilih?.nama ?? ''} placeholder="Contoh: Susu full cream" />
    <label><span class="mb-1 block text-sm font-medium">Satuan dalam resep</span>
      <select name="satuan" class="w-full rounded-lg border border-stone-300 px-3" disabled={!!data.dipilih} value={form?.nilai?.satuan ?? data.dipilih?.satuan ?? 'ml'}><option value="ml">ml — cairan</option><option value="gram">gram — bahan timbang</option><option value="pcs">pcs — per buah</option></select>
    </label>
    {#if data.dipilih}<input type="hidden" name="satuan" value={data.dipilih.satuan} />{/if}
    <fieldset class="flex flex-col gap-3 border-t border-stone-300 pt-4"><legend class="font-semibold">{data.dipilih ? 'Catat harga baru (opsional)' : 'Harga bahan'}</legend>
      <p class="text-xs text-stone-600">Gunakan satuan resep: 1 liter = 1000 ml, 1 kg = 1000 gram. Isi harga kemasan utuh. Ini mengatur harga HPP, tidak mencatat uang keluar.</p>
      <Kolom label="Isi kemasan dalam satuan resep" name="jumlah_kemasan" type="number" min="0.001" step="any" required={!data.dipilih} value={form?.nilai?.jumlah_kemasan ?? ''} placeholder="Contoh: 1000" />
      <Kolom label="Harga satu kemasan (Rp)" name="harga_total" type="number" min="0" step="any" required={!data.dipilih} value={form?.nilai?.harga_total ?? ''} placeholder="Contoh: 20000" />
      <Kolom label="Berlaku mulai tanggal" name="berlaku_dari" type="date" required value={form?.nilai?.berlaku_dari ?? data.hariIni} />
      {#if data.dipilih}<p class="text-xs text-stone-600">Kosongkan harga untuk hanya mengubah nama. Harga tanggal lama tidak ditimpa; gunakan tanggal baru untuk perubahan harga.</p>{/if}
    </fieldset>
    {/key}
    <div class="aksi-form">{#if data.dipilih}<a href="/katalog/bahan/non-bean" class="tombol-tautan">Batal</a>{/if}<Tombol type="submit" disabled={mengirim}>{mengirim ? 'Menyimpan…' : 'Simpan bahan'}</Tombol></div>
    <a href="/kas/pengeluaran" class="text-sm underline">Catat pembayaran pembelian di Buku Kas →</a>
  </form>
  {/if}
  {#if data.dipilih}
    <details class="rounded-xl bg-white p-4"><summary class="cursor-pointer font-medium">Riwayat harga</summary><ul class="mt-3 flex flex-col gap-3">{#each data.riwayat as h (h.id)}<li class="text-sm"><strong>{hargaSatuan(h.harga_satuan)}/{data.dipilih.satuan}</strong> · {tanggalSingkat(h.berlaku_dari)}<p class="text-xs text-stone-500">{h.catatan}</p></li>{/each}</ul></details>
  {/if}
  <h2 class="font-semibold">Daftar bahan</h2>
  <ul class="flex flex-col gap-3">{#each data.bahan as b (b.id)}<li class="flex items-center justify-between gap-3 rounded-xl bg-white p-4 shadow-sm"><div><strong class="text-sm">{b.nama}</strong><p class="text-xs text-stone-600">{b.harga_satuan === null ? 'Harga belum tersedia' : `${hargaSatuan(b.harga_satuan)}/${b.satuan}`}</p></div>{#if data.owner}<a href="?id={b.id}" class="tombol-tautan">Ubah / harga</a>{/if}</li>{:else}<li class="keadaan-kosong">Belum ada bahan non-bean.</li>{/each}</ul>
</section>
