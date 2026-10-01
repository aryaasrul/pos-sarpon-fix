<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah } from '$lib/domain/format';
  import {
    tambah, ubahQty, totalKeranjang, kunciBaris, type BarisKeranjang
  } from '$lib/domain/keranjang';

  let { data, form } = $props();

  let isi = $state<BarisKeranjang[]>([]);
  let wadahId = $state(data.wadah[0]?.id ?? 0);
  let kunciIdem = $state(crypto.randomUUID());

  const total = $derived(totalKeranjang(isi));

  function pilih(m: (typeof data.menu)[number]) {
    isi = tambah(isi, {
      produkId: m.produk_id,
      bahanBeanId: m.bahan_bean_id,
      nama: m.produk_nama,
      beanNama: m.bean_nama,
      harga: m.harga_jual
    });
  }

  const muatan = $derived(JSON.stringify(
    isi.map((b) => ({ produk_id: b.produkId, bahan_bean_id: b.bahanBeanId, qty: b.qty }))
  ));

  $effect(() => {
    if (form?.berhasil) {
      isi = [];
      kunciIdem = crypto.randomUUID();
    }
  });
</script>

<svelte:head><title>Kasir — Toko Terang</title></svelte:head>

<section class="mx-auto max-w-lg p-4">
  <h1 class="mb-3 text-xl font-bold text-stone-900">Kasir</h1>

  {#if !data.adaShift}
    <Pesan>Belum ada shift terbuka. Buka shift dulu di menu Shift.</Pesan>
  {/if}

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  <ul class="mt-3 grid grid-cols-2 gap-2">
    {#each data.menu as m (`${m.produk_id}-${m.bahan_bean_id ?? 0}`)}
      <li>
        <button
          type="button"
          onclick={() => pilih(m)}
          class="w-full rounded-xl bg-white p-3 text-left shadow-sm
                 transition active:scale-[0.98]"
        >
          <span class="block font-semibold text-stone-900">{m.produk_nama}</span>
          {#if m.bean_nama}
            <span class="block text-xs text-stone-500">{m.bean_nama}</span>
          {/if}
          <span class="mt-1 block font-medium text-stone-900">{rupiah(m.harga_jual)}</span>
        </button>
      </li>
    {/each}
  </ul>

  {#if isi.length > 0}
    <div class="mt-4 rounded-xl bg-white p-3 shadow-sm">
      <ul class="divide-y divide-stone-100">
        {#each isi as b (kunciBaris(b))}
          <li class="flex items-center gap-3 py-2">
            <div class="flex-1">
              <p class="font-medium text-stone-900">{b.nama}</p>
              {#if b.beanNama}
                <p class="text-xs text-stone-500">{b.beanNama}</p>
              {/if}
              <p class="text-sm text-stone-600">{rupiah(b.harga)}</p>
            </div>
            <div class="flex items-center gap-2">
              <button
                type="button" aria-label="Kurangi"
                class="size-8 rounded-lg bg-stone-100 font-bold"
                onclick={() => (isi = ubahQty(isi, kunciBaris(b), b.qty - 1))}
              >−</button>
              <span class="w-6 text-center font-medium">{b.qty}</span>
              <button
                type="button" aria-label="Tambah"
                class="size-8 rounded-lg bg-stone-100 font-bold"
                onclick={() => (isi = ubahQty(isi, kunciBaris(b), b.qty + 1))}
              >+</button>
            </div>
          </li>
        {/each}
      </ul>

      <form method="POST" action="?/simpan" class="mt-3 flex flex-col gap-3" use:enhance>
        <input type="hidden" name="items" value={muatan} />
        <input type="hidden" name="kunci_idempotensi" value={kunciIdem} />

        <label class="block">
          <span class="mb-1 block text-sm font-medium text-stone-600">Bayar lewat</span>
          <select
            name="wadah_id" bind:value={wadahId}
            class="w-full rounded-lg border border-stone-300 px-3 py-2.5"
          >
            {#each data.wadah as w (w.id)}
              <option value={w.id}>{w.nama}</option>
            {/each}
          </select>
        </label>

        <div class="flex items-center justify-between text-lg font-bold">
          <span>Total</span><span>{rupiah(total)}</span>
        </div>

        <Tombol type="submit" disabled={!data.adaShift}>Simpan transaksi</Tombol>
      </form>
    </div>
  {/if}
</section>
