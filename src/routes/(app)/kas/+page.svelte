<script lang="ts">
  import { enhance } from '$app/forms';
  import { page } from '$app/state';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah, tanggalSingkat } from '$lib/domain/format';

  let { data, form } = $props();
  let tab = $state<'catat' | 'transfer' | 'wadah' | null>(null);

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
  <header><p class="label-kecil">Keuangan toko</p><h1 class="text-xl font-bold text-stone-900">Buku kas</h1><p class="keterangan-halaman">Lihat posisi uang, catat pengeluaran, dan kelola modal.</p></header>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}
  {#if page.url.searchParams.get('tersimpan') === 'pengeluaran'}<Pesan jenis="sukses">Pengeluaran tercatat. Saldo kas sudah diperbarui.</Pesan>{/if}
  <a href="/kas/pengeluaran" class="flex min-h-12 items-center justify-center gap-2 rounded-lg bg-black px-5 py-3 font-medium text-white">+ Catat pengeluaran</a>

  <div class="saldo-utama rounded-xl bg-white p-4 shadow-sm">
    <p class="text-sm text-stone-500">Total seluruh wadah</p>
    <p class="text-2xl font-bold text-stone-900">{rupiah(totalSaldo)}</p>
    <ul class="mt-3 flex flex-col gap-1 border-t border-stone-100 pt-3">
      {#each data.saldo as w (w.id)}
        <li class="flex justify-between text-sm">
          <span class="text-stone-600">{w.nama}</span>
          <span class="font-medium">{rupiah(w.saldo)}</span>
        </li>
      {:else}
        <li class="text-sm text-stone-500">Belum ada wadah kas. Tambahkan laci, rekening, atau e-wallet dulu.</li>
      {/each}
    </ul>
    <div class="mt-3 flex justify-end">
      <Tombol jenis="kedua" onclick={() => (tab = tab === 'wadah' ? null : 'wadah')} aria-expanded={tab === 'wadah'} aria-controls="form-wadah">
        {tab === 'wadah' ? 'Batal tambah wadah' : '+ Tambah wadah kas'}
      </Tombol>
    </div>
  </div>

  {#if tab === 'wadah'}
    <form id="form-wadah" method="POST" action="?/wadah" class="flex flex-col gap-3 rounded-xl bg-white p-4
                                                shadow-sm" use:enhance>
      <h2 class="font-semibold">Wadah kas baru</h2>
      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Nama</span>
        <input name="nama" required maxlength="100" placeholder="Laci kasir / BCA / GoPay"
               class="w-full rounded-lg border border-stone-300 px-3 py-2.5" />
      </label>
      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Jenis</span>
        <select name="jenis" class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
          <option value="tunai">Tunai</option>
          <option value="bank">Bank</option>
          <option value="ewallet">E-wallet</option>
        </select>
      </label>
      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Saldo awal (Rp)</span>
        <input name="saldo_awal" type="number" min="0" step="1" inputmode="numeric" placeholder="0"
               class="w-full rounded-lg border border-stone-300 px-3 py-2.5" />
      </label>
      <p class="text-xs text-stone-500">
        Isi uang yang ada di wadah ini sekarang. Saldo awal dicatat sebagai modal, bukan pendapatan.
        Kosongkan bila wadah masih kosong.
      </p>
      <div class="aksi-form"><Tombol jenis="kedua" onclick={() => (tab = null)}>Batal</Tombol><Tombol type="submit">Simpan wadah</Tombol></div>
    </form>
  {/if}

  <details class="rounded-xl bg-white p-4 shadow-sm">
    <summary class="cursor-pointer text-sm font-semibold text-stone-700">Modal & pengambilan pribadi</summary>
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
  </details>

  <div class="flex gap-2">
    <Tombol jenis="kedua" onclick={() => (tab = tab === 'catat' ? null : 'catat')}>
      Catat modal / prive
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

<style>
  .saldo-utama { margin-top: 8px; box-shadow: 5px 5px 0 0 var(--mustard) !important; }
  .saldo-utama > p:first-child { font-family: var(--mono); font-size: 10px; font-weight: 700; text-transform: uppercase; }
  .saldo-utama > p:last-of-type { font-size: clamp(30px, 4vw, 42px); font-weight: 800; letter-spacing: -1px; margin-top: 8px; }
  .saldo-utama ul { display: grid; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); gap: 12px; margin-top: 18px; padding-top: 16px; }
  .saldo-utama li { flex-direction: column; gap: 4px; padding: 10px 12px; border: var(--garis); background: var(--kertas); }
</style>
