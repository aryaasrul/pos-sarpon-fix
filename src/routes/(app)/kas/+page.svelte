<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah, tanggalSingkat } from '$lib/domain/format';

  let { data, form } = $props();
  let tab = $state<'catat' | 'transfer' | null>(null);

  const totalSaldo = $derived(data.saldo.reduce((n, w) => n + w.saldo, 0));

  const kelompok = $derived({
    beban:   data.kategori.filter((k) => k.tipe_akun === 'beban'),
    persediaan: data.kategori.filter((k) => k.tipe_akun === 'persediaan'),
    ekuitas: data.kategori.filter((k) => k.tipe_akun === 'ekuitas')
  });

  $effect(() => { if (form?.berhasil) tab = null; });
</script>

<svelte:head><title>Kas — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <h1 class="text-xl font-bold text-stone-900">Kas</h1>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  <div class="rounded-xl bg-white p-4 shadow-sm">
    <p class="text-sm text-stone-500">Total seluruh wadah</p>
    <p class="text-2xl font-bold text-stone-900">{rupiah(totalSaldo)}</p>
    <ul class="mt-3 flex flex-col gap-1 border-t border-stone-100 pt-3">
      {#each data.saldo as w (w.id)}
        <li class="flex justify-between text-sm">
          <span class="text-stone-600">{w.nama}</span>
          <span class="font-medium">{rupiah(w.saldo)}</span>
        </li>
      {/each}
    </ul>
  </div>

  <div class="rounded-xl bg-white p-4 shadow-sm">
    <p class="text-sm font-semibold text-stone-700">Modal</p>
    <dl class="mt-2 flex flex-col gap-1 text-sm">
      <div class="flex justify-between">
        <dt class="text-stone-600">Modal masuk</dt>
        <dd class="font-medium">{rupiah(data.ekuitas.modal)}</dd>
      </div>
      <div class="flex justify-between">
        <dt class="text-stone-600">Diambil pribadi</dt>
        <dd class="font-medium">{rupiah(data.ekuitas.prive)}</dd>
      </div>
      <div class="flex justify-between border-t border-stone-100 pt-1">
        <dt class="font-medium text-stone-900">Belum balik</dt>
        <dd class="font-semibold">{rupiah(data.ekuitas.selisih)}</dd>
      </div>
    </dl>
    <p class="mt-2 text-xs text-stone-400">
      Modal dan prive tidak dihitung sebagai pendapatan maupun biaya.
    </p>
  </div>

  <div class="flex gap-2">
    <Tombol jenis="kedua" onclick={() => (tab = tab === 'catat' ? null : 'catat')}>
      Catat uang
    </Tombol>
    <Tombol jenis="kedua" onclick={() => (tab = tab === 'transfer' ? null : 'transfer')}>
      Pindah wadah
    </Tombol>
    <a href="/kas/tutup" class="rounded-lg bg-stone-100 px-4 py-2.5 font-medium">Tutup kasir</a>
  </div>

  {#if tab === 'catat'}
    <form method="POST" action="?/catat" class="flex flex-col gap-3 rounded-xl bg-white p-4
                                                shadow-sm" use:enhance>
      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Kategori</span>
        <select name="kategori" required
                class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
          <optgroup label="Biaya operasional">
            {#each kelompok.beban as k (k.kode)}<option value={k.kode}>{k.nama}</option>{/each}
          </optgroup>
          <optgroup label="Persediaan">
            {#each kelompok.persediaan as k (k.kode)}<option value={k.kode}>{k.nama}</option>{/each}
          </optgroup>
          <optgroup label="Modal & prive">
            {#each kelompok.ekuitas as k (k.kode)}<option value={k.kode}>{k.nama}</option>{/each}
          </optgroup>
        </select>
      </label>

      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Wadah</span>
        <select name="wadah_id" required
                class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
          {#each data.saldo as w (w.id)}<option value={w.id}>{w.nama}</option>{/each}
        </select>
      </label>

      <input name="jumlah" type="number" required placeholder="Jumlah (Rp)"
             class="rounded-lg border border-stone-300 px-3 py-2.5" />
      <input name="catatan" placeholder="Catatan (opsional)"
             class="rounded-lg border border-stone-300 px-3 py-2.5" />

      <p class="text-xs text-stone-500">
        Isi jumlah positif. Masuk atau keluar ditentukan kategorinya.
      </p>
      <Tombol type="submit">Simpan</Tombol>
    </form>
  {/if}

  {#if tab === 'transfer'}
    <form method="POST" action="?/transfer" class="flex flex-col gap-3 rounded-xl bg-white p-4
                                                   shadow-sm" use:enhance>
      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Dari</span>
        <select name="dari" class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
          {#each data.saldo as w (w.id)}<option value={w.id}>{w.nama}</option>{/each}
        </select>
      </label>
      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Ke</span>
        <select name="ke" class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
          {#each data.saldo as w (w.id)}<option value={w.id}>{w.nama}</option>{/each}
        </select>
      </label>
      <input name="jumlah" type="number" required placeholder="Jumlah (Rp)"
             class="rounded-lg border border-stone-300 px-3 py-2.5" />
      <input name="catatan" placeholder="Catatan (opsional)"
             class="rounded-lg border border-stone-300 px-3 py-2.5" />
      <Tombol type="submit">Pindahkan</Tombol>
    </form>
  {/if}

  <h2 class="mt-2 font-semibold text-stone-700">Gerakan terakhir</h2>
  <ul class="flex flex-col gap-1">
    {#each data.gerakan as g (g.id)}
      <li class="flex items-baseline justify-between rounded-lg bg-white px-3 py-2 shadow-sm">
        <div>
          <span class="text-sm font-medium text-stone-900">
            {g.kas_kategori?.nama ?? g.kategori_kode}
          </span>
          <span class="ml-2 text-xs text-stone-400">
            {tanggalSingkat(g.terjadi_pada)} · {g.kas_wadah?.nama ?? '—'}
          </span>
          {#if g.catatan}<p class="text-xs text-stone-500">{g.catatan}</p>{/if}
        </div>
        <span class="font-medium {g.jumlah > 0 ? 'text-green-700' : 'text-stone-900'}">
          {rupiah(g.jumlah)}
        </span>
      </li>
    {/each}
  </ul>
</section>
