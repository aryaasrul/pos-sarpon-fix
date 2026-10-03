<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  let { data, form } = $props();
  let mengirim = $state(false);
</script>
<svelte:head><title>Catat pengeluaran — Toko Terang</title></svelte:head>
<section class="flex flex-col gap-4">
  <a href="/kas" class="text-sm text-stone-500">← Buku kas</a>
  <h1>Catat pengeluaran</h1>
  <p class="text-sm text-stone-600">Catat biaya operasional atau pembayaran persediaan dari wadah uang toko.</p>
  {#if form?.pesan}<Pesan>{form.pesan}</Pesan>{/if}
  <form method="POST" class="flex flex-col gap-4 rounded-xl bg-white p-4 shadow-sm" use:enhance={() => { mengirim = true; return async ({ update }) => { try { await update(); } finally { mengirim = false; } }; }}>
    <label><span class="mb-1 block text-sm font-medium">Kategori pengeluaran</span><select name="kategori" required value={form?.nilai?.kategori ?? ''} class="w-full rounded-lg border border-stone-300 px-3"><option value="" disabled>Pilih kategori</option>{#each [{ tipe: 'beban', nama: 'Biaya operasional' }, { tipe: 'persediaan', nama: 'Belanja persediaan' }] as grup}<optgroup label={grup.nama}>{#each data.kategori.filter((k) => k.tipe_akun === grup.tipe) as k (k.kode)}<option value={k.kode}>{k.nama}</option>{/each}</optgroup>{/each}</select></label>
    <label><span class="mb-1 block text-sm font-medium">Dibayar dari</span><select name="wadah_id" required value={form?.nilai?.wadah_id ?? ''} class="w-full rounded-lg border border-stone-300 px-3"><option value="" disabled>Pilih wadah uang</option>{#each data.wadah as w (w.id)}<option value={w.id}>{w.nama}</option>{/each}</select></label>
    <Kolom label="Jumlah pengeluaran (Rp)" name="jumlah" type="number" min="0.01" step="0.01" required value={form?.nilai?.jumlah ?? ''} placeholder="Contoh: 50000" />
    <Kolom label="Catatan (opsional)" name="catatan" value={form?.nilai?.catatan ?? ''} placeholder="Contoh: Pembelian susu 2 liter" />
    <p class="text-xs text-stone-600">Pembelian bean dicatat lewat Katalog agar stok dan kas diperbarui bersama. Jangan catat pembayaran bean dua kali.</p>
    <div class="aksi-form"><a href="/kas" class="tombol-tautan">Batal</a><Tombol type="submit" disabled={mengirim || !data.wadah.length}>{mengirim ? 'Menyimpan…' : 'Simpan pengeluaran'}</Tombol></div>
  </form>
  <a href="/katalog/bahan/non-bean" class="text-sm underline">Atur harga bahan non-bean untuk HPP →</a>
</section>
