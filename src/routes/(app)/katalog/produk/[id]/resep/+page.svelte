<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import type { BarisResep } from '$lib/services/resep';
  import { rupiah, hargaSatuan } from '$lib/domain/format';
  import { untrack } from 'svelte';
  import { JENIS_VARIAN, LABEL_JENIS } from '$lib/domain/varian-bean';

  let { data, form } = $props();
  let baris = $state<BarisResep[]>(untrack(() => data.resep?.baris.map((b) => ({ ...b })) ?? []));
  let mengirim = $state(false);

  const muatan = $derived(JSON.stringify(
    baris.map((b) => ({
      peran: b.peran,
      bahan_id: b.peran === 'bean' ? null : b.bahan_id,
      jumlah: Number(b.jumlah)
    }))
  ));

  const adaSlotBean = $derived(baris.some((b) => b.peran === 'bean'));
  const gramTerdaftar = $derived(new Map(data.menuBean.map((m) => [m.varian_id, m.gram])));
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

  <details class="rounded-xl bg-white p-4 shadow-sm" open>
    <summary class="cursor-pointer font-semibold">HPP & harga jual resep tersimpan</summary>
    <p class="mt-2 text-xs text-stone-600">HPP = takaran × harga bahan + biaya lain per porsi. Angka di bawah diperbarui setelah resep disimpan.</p>
    <p class="mt-2 text-sm">Biaya lain per porsi: <strong>{rupiah(Number(data.produk.biaya_lain))}</strong></p>
    {#if !data.resep}<p class="mt-3 text-sm text-stone-500">Simpan resep pertama untuk melihat HPP.</p>
    {:else if !data.harga.length}<p class="mt-3 text-sm text-stone-500">{data.pakaiBean ? 'Belum ada lot bean bersisa dari varian di daftar bean menu ini. Isi “Bean yang dipakai” di bawah.' : 'Tambahkan lot bean yang masih tersedia untuk melihat HPP dan harga jual.'}</p>
    {:else}<ul class="mt-3 flex flex-col gap-3">{#each data.harga as h (h.bahan_bean_id ?? 0)}<li class="border-t border-stone-200 pt-3"><p class="text-sm font-medium">{h.bean_nama ?? 'Tanpa bean'}</p><div class="mt-2 flex flex-wrap justify-between gap-2 text-sm"><span>HPP: <strong>{h.hpp === null ? 'Harga bahan belum lengkap' : rupiah(h.hpp)}</strong></span><span>Harga jual: <strong>{h.harga_jual === null ? 'Belum tersedia' : rupiah(h.harga_jual)}</strong></span></div></li>{/each}</ul>{/if}
    <a href="/katalog/bahan/non-bean" class="mt-3 inline-block text-sm underline">Kelola harga bahan non-bean →</a>
  </details>
  {#if data.owner}
  <details class="rounded-xl bg-white p-4 shadow-sm"><summary class="cursor-pointer font-semibold">Atur biaya lain & harga jual</summary>
    <form method="POST" action="?/harga" class="mt-4 flex flex-col gap-3" use:enhance>
      <Kolom label="Biaya lain per porsi (Rp)" name="biaya_lain" type="number" min="0" step="any" value={data.produk.biaya_lain} required />
      <p class="text-xs text-stone-600">Contoh: gelas, tutup, dan biaya tetap per porsi yang belum masuk bahan resep.</p>
      <Kolom label="Kenaikan dari HPP (%)" name="margin" type="number" min="0" max="999.99" step="0.01" value={Number(data.produk.margin) * 100} required />
      <Kolom label="Pembulatan harga jual (Rp)" name="pembulatan" type="number" min="1" step="1" value={data.produk.pembulatan} required />
      <p class="text-xs text-stone-600">{data.produk.harga_mode === 'tetap' ? 'Produk ini memakai harga jual tetap. Kenaikan dan pembulatan tidak mengubah harga jualnya.' : 'Harga jual = HPP ditambah persentase kenaikan, lalu dibulatkan ke atas.'}</p>
      <Tombol type="submit">Simpan pengaturan harga</Tombol>
    </form>
  </details>
  {#if data.pakaiBean}
  <section id="bean-dipakai" class="rounded-xl bg-white p-4 shadow-sm">
    <h2 class="font-semibold">Bean yang dipakai</h2>
    <p class="mt-1 text-xs text-stone-600">
      Isi takaran (gram) untuk setiap varian yang boleh dipakai menu ini. Kosongkan untuk mengeluarkan
      varian dari daftar. Menu hanya muncul di Kasir dengan lot dari varian yang terdaftar.
    </p>
    {#if !data.varian.length}
      <p class="mt-3 text-sm text-stone-500">Belum ada varian. <a href="/katalog/bahan/varian" class="underline">Tambah varian bean →</a></p>
    {:else}
      <form method="POST" action="?/bean" class="mt-3 flex flex-col gap-3" use:enhance={() => async ({ update }) => update({ reset: false })}>
        {#each JENIS_VARIAN as jenis (jenis)}
          {@const isi = data.varian.filter((v) => v.jenis === jenis)}
          {#if isi.length}
            <fieldset class="flex flex-col gap-2">
              <legend class="label-kecil">{LABEL_JENIS[jenis]}</legend>
              {#each isi as v (v.id)}
                <label class="flex items-center justify-between gap-3 text-sm">
                  <span class="text-stone-900">{v.nama}{#if !v.aktif}<span class="text-xs text-stone-500"> · nonaktif</span>{/if}</span>
                  <span class="flex items-center gap-2">
                    <input type="number" name="gram_{v.id}" min="0.1" step="0.1" placeholder="—"
                           value={gramTerdaftar.get(v.id) ?? ''}
                           class="w-24 rounded-lg border border-stone-300 px-3 py-2 text-right" />
                    <span class="text-stone-500">g</span>
                  </span>
                </label>
              {/each}
            </fieldset>
          {/if}
        {/each}
        <p class="text-xs text-stone-500"><a href="/katalog/bahan/varian" class="underline">Kelola varian</a></p>
        <Tombol type="submit">Simpan daftar bean</Tombol>
      </form>
    {/if}
  </section>
  {/if}

  <h2 class="font-semibold">Takaran per porsi</h2>

  <ul class="flex flex-col gap-2">
    {#each baris as b, i (i)}
      <li class="baris-resep rounded-xl bg-white p-3 shadow-sm">
        <div class="bahan-resep">
        {#if b.peran === 'bean'}
          <div><span class="font-medium text-stone-900">Bean kopi</span><p class="text-xs text-stone-500">Lot dipilih saat menerima pesanan. Takaran di sini tidak dipakai — takaran diatur di “Bean yang dipakai”.</p></div>
        {:else}
          <label><span class="mb-1 block text-sm font-medium">Bahan resep</span>
          <select
            bind:value={b.bahan_id}
            class="w-full rounded-lg border border-stone-300 px-3 py-2 text-sm"
          >
            {#each data.bahan as bh (bh.id)}
              <option value={bh.id}>{bh.nama} ({bh.satuan})</option>
            {/each}
          </select>
          </label>
          {@const dipilih = data.bahan.find((bh) => bh.id === b.bahan_id)}
          <p class="mt-1 text-xs text-stone-500">{dipilih?.harga_satuan == null ? 'Harga bahan belum diisi' : `${hargaSatuan(dipilih.harga_satuan)}/${dipilih.satuan}`}</p>
        {/if}
        </div>
        <label class="takaran-resep"><span class="mb-1 block text-sm font-medium">Takaran ({b.peran === 'bean' ? 'gram' : data.bahan.find((bh) => bh.id === b.bahan_id)?.satuan ?? 'satuan'})</span>
        <input
          type="number" min="0.001" step="0.001" bind:value={b.jumlah}
          class="w-full rounded-lg border border-stone-300 px-3 py-2 text-sm"
        />
        </label>
        <button
          type="button" aria-label="Hapus baris"
          class="hapus-resep rounded-lg border border-red-200 bg-red-50 px-3 py-3 text-sm text-red-700"
          onclick={() => (baris = baris.filter((_, j) => j !== i))}
        >Hapus</button>
      </li>
    {:else}<li class="keadaan-kosong"><strong>Resep masih kosong</strong>Tambahkan bean kopi atau bahan lain untuk menentukan takaran per porsi.</li>
    {/each}
  </ul>

  <div class="flex gap-2">
    <Tombol
      jenis="kedua"
      disabled={adaSlotBean}
      onclick={() => (baris = [...baris, { peran: 'bean', bahan_id: null, jumlah: 15 }])}
    >+ Tambah bean kopi</Tombol>
    <Tombol
      jenis="kedua"
      disabled={!data.bahan.length}
      onclick={() => (baris = [...baris,
        { peran: 'tetap', bahan_id: data.bahan[0]?.id ?? null, jumlah: 1 }])}
    >+ Tambah bahan lain</Tombol>
  </div>
  {#if !data.bahan.length}<p class="text-sm text-stone-500">Belum ada bahan non-bean. <a href="/katalog/bahan/non-bean" class="underline">Tambah bahan terlebih dahulu →</a></p>{/if}

  <form method="POST" action="?/simpan" class="flex flex-col gap-3" use:enhance={() => { mengirim = true; return async ({ update }) => { try { await update(); } finally { mengirim = false; } }; }}>
    <input type="hidden" name="baris" value={muatan} />
    <Kolom label="Catatan perubahan" name="catatan" placeholder="Takaran dinaikkan jadi 16g" />
    <p class="text-xs text-stone-500">
      Menyimpan akan membuat versi baru. Versi lama tetap tersimpan sebagai riwayat.
    </p>
    <Tombol type="submit" disabled={!baris.length || mengirim}>{mengirim ? 'Menyimpan…' : 'Simpan resep baru'}</Tombol>
  </form>
  {:else}<p class="text-sm text-stone-500">Pengubahan resep dan harga hanya tersedia untuk owner.</p>{/if}
</section>

<style>
  .baris-resep { display: grid; grid-template-columns: minmax(0, 1fr) 180px auto; gap: 16px; align-items: end; }
  .bahan-resep { min-width: 0; align-self: center; }
  @media (max-width: 640px) { .baris-resep { grid-template-columns: minmax(0, 1fr) auto; gap: 14px; } .bahan-resep { grid-column: 1 / -1; } .takaran-resep { min-width: 0; } }
  .hapus-resep {
    min-height: 48px; padding: 0 14px; background: var(--oranye) !important; color: var(--tinta) !important;
    border: var(--garis) !important; box-shadow: var(--bayangan);
    font-family: var(--mono); font-size: 12px; font-weight: 700; text-transform: uppercase;
    transition: transform var(--cepat) var(--ease), box-shadow var(--cepat) var(--ease);
  }
  @media (hover: hover) { .hapus-resep:hover { transform: translate(-2px, -2px); box-shadow: var(--bayangan-naik); } }
  .hapus-resep:active { transform: translate(3px, 3px); box-shadow: var(--bayangan-tekan); transition-duration: 90ms; }
</style>
