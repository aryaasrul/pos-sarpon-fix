<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah } from '$lib/domain/format';

  let { data, form } = $props();

  const sudah = $derived(new Map(data.sudahDitutup.map((r) => [r.wadah_id, r])));
  // K-SALDO: saldo hanya untuk owner (data.saldo kosong untuk kasir).
  const petaSaldo = $derived(new Map(data.saldo.map((w) => [w.id, w.saldo])));
</script>

<svelte:head><title>Tutup kasir — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div><p class="label-kecil">Akhir hari kerja</p><h1 class="text-xl font-bold text-stone-900">Tutup kasir</h1></div>
  <p class="text-sm text-stone-500">
    Hitung fisik tiap wadah, lalu masukkan angkanya. Selisih tercatat sebagai biaya
    bernama, tidak hilang diam-diam.
  </p>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  {#each data.wadah as w (w.id)}
    {@const tutup = sudah.get(w.id)}
    <div class="rounded-xl bg-white p-4 shadow-sm">
      <div class="flex items-baseline justify-between">
        <h2 class="font-semibold text-stone-900">{w.nama}</h2>
        {#if data.peran === 'owner'}
          <span class="text-sm text-stone-500">Sistem {rupiah(petaSaldo.get(w.id) ?? 0)}</span>
        {/if}
      </div>

      {#if tutup}
        <dl class="mt-2 flex flex-col gap-1 text-sm">
          <div class="flex justify-between">
            <dt class="text-stone-600">Hasil hitung</dt>
            <dd>{rupiah(tutup.saldo_fisik)}</dd>
          </div>
          <div class="flex justify-between">
            <dt class="text-stone-600">Selisih</dt>
            <dd class="font-medium {tutup.selisih === 0 ? 'text-green-700' : 'text-red-600'}">
              {rupiah(tutup.selisih)}
            </dd>
          </div>
        </dl>
        <p class="mt-2 text-xs text-stone-400">Sudah ditutup hari ini.</p>
      {:else}
        <form method="POST" class="mt-3 flex flex-col gap-2" use:enhance>
          <input type="hidden" name="wadah_id" value={w.id} />
          <input name="saldo_fisik" type="number" required
                 placeholder={w.jenis === 'tunai' ? 'Hasil hitung laci' : 'Saldo di rekening'}
                 class="rounded-lg border border-stone-300 px-3 py-2.5" />
          <input name="catatan" placeholder="Catatan (opsional)"
                 class="rounded-lg border border-stone-300 px-3 py-2.5" />
          <Tombol type="submit">Tutup {w.nama}</Tombol>
        </form>
      {/if}
    </div>
  {/each}
</section>
