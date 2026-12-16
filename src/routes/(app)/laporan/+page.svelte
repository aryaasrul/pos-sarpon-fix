<script lang="ts">
  import { rupiah } from '$lib/domain/format';
  let { data } = $props();

  const labelTipe: Record<string, string> = {
    pendapatan: 'Pemasukan penjualan',
    persediaan: 'Belanja persediaan',
    beban: 'Biaya operasional',
    ekuitas: 'Modal & prive',
    transfer: 'Pindah antar wadah'
  };

  const kelompokKas = $derived(
    Object.entries(
      data.kas.reduce<Record<string, typeof data.kas>>((peta, b) => {
        (peta[b.tipe_akun] ??= []).push(b);
        return peta;
      }, {})
    )
  );

  const bersihPositif = $derived(data.laba.laba_bersih >= 0);
</script>

<svelte:head><title>Laporan — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div class="flex items-center justify-between">
    <div><p class="label-kecil">Kinerja toko</p><h1 class="text-xl font-bold text-stone-900">Laporan</h1><p class="keterangan-halaman">Kenali hasil penjualan dan ke mana uang toko bergerak.</p></div>
    <a href="/laporan/lot" class="rounded-lg bg-stone-100 px-3 py-2 text-sm font-medium">
      Per lot
    </a>
  </div>

  <form method="GET" class="flex gap-2">
    <input name="dari" type="date" value={data.dari} aria-label="Tanggal mulai"
           class="flex-1 rounded-lg border border-stone-300 px-3 py-2 text-sm" />
    <input name="sampai" type="date" value={data.sampai} aria-label="Tanggal akhir"
           class="flex-1 rounded-lg border border-stone-300 px-3 py-2 text-sm" />
    <button type="submit" class="rounded-lg bg-stone-900 px-4 py-2 text-sm font-medium
                                 text-white">Lihat</button>
  </form>

  <div class="ringkasan-laporan">
    <div><p>Pendapatan</p><strong>{rupiah(data.laba.pendapatan)}</strong><span>Penjualan dalam periode ini</span></div>
    <div class="hasil-bersih"><p>Laba bersih</p><strong class:rugi={!bersihPositif}>{rupiah(data.laba.laba_bersih)}</strong><span>Setelah HPP, biaya, dan susut</span></div>
  </div>

  <div class="rounded-xl bg-white p-4 shadow-sm">
    <h2 class="mb-3 font-semibold text-stone-900">Laba rugi</h2>
    <dl class="flex flex-col gap-1.5 text-sm">
      <div class="flex justify-between">
        <dt class="text-stone-600">Pendapatan</dt>
        <dd class="font-medium">{rupiah(data.laba.pendapatan)}</dd>
      </div>
      <div class="flex justify-between">
        <dt class="text-stone-600">HPP terjual</dt>
        <dd class="font-medium">−{rupiah(data.laba.hpp_terjual)}</dd>
      </div>
      <div class="flex justify-between border-t border-stone-100 pt-1.5">
        <dt class="font-medium text-stone-900">Laba kotor</dt>
        <dd class="font-semibold">{rupiah(data.laba.laba_kotor)}</dd>
      </div>
      <div class="flex justify-between">
        <dt class="text-stone-600">Biaya operasional</dt>
        <dd class="font-medium">−{rupiah(data.laba.beban)}</dd>
      </div>
      <div class="flex justify-between">
        <dt class="text-stone-600">Susut & waste</dt>
        <dd class="font-medium text-red-600">−{rupiah(data.laba.susut)}</dd>
      </div>
      <div class="flex justify-between border-t border-stone-200 pt-2">
        <dt class="text-base font-bold text-stone-900">Laba bersih</dt>
        <dd class="text-base font-bold {bersihPositif ? 'text-green-700' : 'text-red-600'}">
          {rupiah(data.laba.laba_bersih)}
        </dd>
      </div>
    </dl>

    {#if data.laba.susut > 0}
      <p class="mt-3 rounded-lg bg-amber-50 px-3 py-2 text-xs text-amber-800">
        Susut {rupiah(data.laba.susut)} adalah bean yang hilang tanpa penjualan —
        dial-in, tumpah, sample, dan selisih opname.
      </p>
    {/if}
  </div>

  <div class="rounded-xl bg-white p-4 shadow-sm">
    <h2 class="mb-1 font-semibold text-stone-900">Arus kas</h2>
    <p class="mb-3 text-xs text-stone-500">
      Gerakan uang sebenarnya. Berbeda dari laba rugi: belanja persediaan dan modal
      ikut di sini, tapi tidak memengaruhi untung.
    </p>

    {#each kelompokKas as [tipe, baris] (tipe)}
      <div class="mb-3">
        <p class="mb-1 text-xs font-semibold uppercase tracking-wide text-stone-400">
          {labelTipe[tipe] ?? tipe}
        </p>
        <dl class="flex flex-col gap-1 text-sm">
          {#each baris as b (b.kode)}
            <div class="flex justify-between">
              <dt class="text-stone-600">{b.nama}</dt>
              <dd class="font-medium {b.total > 0 ? 'text-green-700' : 'text-stone-900'}">
                {rupiah(b.total)}
              </dd>
            </div>
          {/each}
        </dl>
      </div>
    {/each}

    {#if data.kas.length === 0}
      <p class="text-sm text-stone-500">Belum ada gerakan kas pada rentang ini.</p>
    {/if}
  </div>
</section>

<style>
  .ringkasan-laporan { display: grid; grid-template-columns: 1fr 1fr; gap: 14px; margin: 8px 0; }
  .ringkasan-laporan > div { padding: 16px; background: var(--putih); border: var(--garis); box-shadow: var(--bayangan); }
  .ringkasan-laporan p, .ringkasan-laporan span { font-family: var(--mono); font-size: 10px; font-weight: 700; text-transform: uppercase; color: var(--kopi); }
  .ringkasan-laporan strong { display: block; font-size: clamp(20px, 3vw, 30px); font-weight: 800; letter-spacing: -.5px; margin: 10px 0 8px; }
  .ringkasan-laporan .hasil-bersih { background: var(--tinta); color: var(--kertas); box-shadow: 5px 5px 0 0 var(--mustard); }
  .ringkasan-laporan .hasil-bersih p, .ringkasan-laporan .hasil-bersih span { color: var(--mustard); }
  .ringkasan-laporan .rugi { color: var(--oranye); }
  @media (max-width: 500px) { .ringkasan-laporan { grid-template-columns: 1fr; gap: 12px; } }
</style>
