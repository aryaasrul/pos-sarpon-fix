<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { gram } from '$lib/domain/format';
  import type { BarisStok } from '$lib/services/stok';

  let { data, form } = $props();
  let terpilih = $state<BarisStok | null>(null);
  let modus = $state<'opname' | 'keluar'>('opname');

  function satuanTeks(b: BarisStok, n: number) {
    return b.satuan === 'gram' ? gram(n) : `${n} ${b.satuan}`;
  }

  $effect(() => { if (form?.berhasil) terpilih = null; });
</script>

<svelte:head><title>Stok — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <h1 class="text-xl font-bold text-stone-900">Stok</h1>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  {#if data.menipis.length > 0}
    <div class="rounded-xl bg-amber-50 p-3">
      <p class="text-sm font-semibold text-amber-800">Stok menipis</p>
      <ul class="mt-1 text-sm text-amber-700">
        {#each data.menipis as m (m.id)}
          <li>{m.nama} — sisa {satuanTeks(m, m.stok)}</li>
        {/each}
      </ul>
    </div>
  {/if}

  <ul class="flex flex-col gap-2">
    {#each data.stok as b (b.id)}
      <li class="rounded-xl bg-white p-3 shadow-sm">
        <div class="flex items-center justify-between">
          <div>
            <a href="/stok/{b.id}" class="font-medium text-stone-900">{b.nama}</a>
            <p class="text-xs {b.stok < 0 ? 'text-red-600' : 'text-stone-500'}">
              {satuanTeks(b, b.stok)}
            </p>
          </div>
          <Tombol jenis="kedua" onclick={() => { terpilih = b; modus = 'opname'; }}>
            Catat
          </Tombol>
        </div>

        {#if terpilih?.id === b.id}
          <div class="mt-3 border-t border-stone-100 pt-3">
            <div class="mb-3 flex gap-2">
              <button type="button" onclick={() => (modus = 'opname')}
                class="rounded-lg px-3 py-1.5 text-sm font-medium
                       {modus === 'opname' ? 'bg-stone-900 text-white' : 'bg-stone-100'}">
                Opname
              </button>
              <button type="button" onclick={() => (modus = 'keluar')}
                class="rounded-lg px-3 py-1.5 text-sm font-medium
                       {modus === 'keluar' ? 'bg-stone-900 text-white' : 'bg-stone-100'}">
                Waste / Sample
              </button>
            </div>

            {#if modus === 'opname'}
              <form method="POST" action="?/opname" class="flex flex-col gap-2" use:enhance>
                <input type="hidden" name="bahan_id" value={b.id} />
                <p class="text-xs text-stone-500">
                  Masukkan hasil timbang fisik. Sistem mencatat selisihnya terhadap
                  {satuanTeks(b, b.stok)}.
                </p>
                <input name="jumlah_fisik" type="number" step="0.001" required
                       placeholder="hasil timbang ({b.satuan})"
                       class="rounded-lg border border-stone-300 px-3 py-2" />
                <input name="catatan" placeholder="catatan (opsional)"
                       class="rounded-lg border border-stone-300 px-3 py-2" />
                <Tombol type="submit">Simpan opname</Tombol>
              </form>
            {:else}
              <form method="POST" action="?/keluar" class="flex flex-col gap-2" use:enhance>
                <input type="hidden" name="bahan_id" value={b.id} />
                <select name="jenis" class="rounded-lg border border-stone-300 px-3 py-2">
                  <option value="waste">Waste — dial-in, tumpah, salah bikin</option>
                  <option value="sample">Sample — cupping, tester, internal</option>
                </select>
                <input name="jumlah" type="number" step="0.001" required
                       placeholder="jumlah keluar ({b.satuan})"
                       class="rounded-lg border border-stone-300 px-3 py-2" />
                <input name="catatan" placeholder="catatan (opsional)"
                       class="rounded-lg border border-stone-300 px-3 py-2" />
                <Tombol type="submit">Simpan</Tombol>
              </form>
            {/if}
          </div>
        {/if}
      </li>
    {/each}
  </ul>
</section>
