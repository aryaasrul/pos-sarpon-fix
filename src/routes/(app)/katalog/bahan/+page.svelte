<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import TabKatalog from '$lib/ui/TabKatalog.svelte';
  import PilihVarian from '$lib/ui/PilihVarian.svelte';
  import { LABEL_JENIS, type JenisVarian } from '$lib/domain/varian-bean';
  import { rupiah, gram, hargaSatuan } from '$lib/domain/format';

  let { data, form } = $props();
  let bukaForm = $state(false);
  let bukaStokAwal = $state(false);
</script>

<svelte:head><title>Bahan — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div class="entri-katalog">
    <div><p class="label-kecil">Katalog toko</p><h1 class="text-xl font-bold text-stone-900">Bahan & bean</h1><p class="keterangan-halaman">Kelola bahan resep dan pembelian lot kopi.</p></div>
    <Tombol jenis={bukaForm ? 'kedua' : 'utama'} onclick={() => (bukaForm = !bukaForm)} aria-expanded={bukaForm} aria-controls="form-bean">
      {bukaForm ? 'Batal tambah bean' : '+ Tambah pembelian bean'}
    </Tombol>
  </div>

  <TabKatalog aktif="bahan" />

  {#if data.peran === 'owner'}
    <div class="flex justify-end gap-2">
      <a href="/katalog/bahan/varian" class="tombol-tautan self-center">Kelola varian</a>
      <Tombol jenis="kedua" onclick={() => (bukaStokAwal = !bukaStokAwal)} aria-expanded={bukaStokAwal} aria-controls="form-stok-awal-bean">
        {bukaStokAwal ? 'Batal stok awal' : '+ Stok awal lot bean'}
      </Tombol>
    </div>
  {/if}

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {:else if data.lotDiubah}
    <Pesan jenis="sukses">Lot tersimpan</Pesan>
  {/if}

  {#if (bukaForm || bukaStokAwal) && data.varian.length === 0}
    <Pesan jenis="galat">Tambahkan varian dulu di <a href="/katalog/bahan/varian" class="underline">Kelola varian</a>, lalu pilih di form lot.</Pesan>
  {/if}

  {#if bukaForm}
    <form id="form-bean" method="POST" action="?/beliBean" class="formulir-katalog flex flex-col gap-3 rounded-xl bg-white p-4
                                                   shadow-sm" use:enhance>
      <h2 class="font-semibold">Pembelian bean baru</h2>
      <p class="keterangan-halaman">Isi detail lot dan pembelian. Stok akan bertambah setelah disimpan.</p>
      <Kolom label="Nama lot" name="nama" required placeholder="Gayo Wine Natural — Lot Juli" />
      <PilihVarian varian={data.varian} />
      <p class="text-xs text-stone-500">Varian belum ada? <a href="/katalog/bahan/varian" class="underline">Kelola varian</a></p>
      <Kolom label="Roaster" name="roaster" />
      <Kolom label="Proses" name="proses" placeholder="natural / washed / honey" />
      <Kolom label="Tanggal roast" name="tgl_roast" type="date" />
      <Kolom label="Berat (gram)" name="gram" type="number" required placeholder="1000" />
      <Kolom label="Harga total (Rp)" name="harga_total" type="number" required
             placeholder="145000" />

      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Dibayar dari</span>
        <select name="wadah_id" class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
          {#each data.wadah as w (w.id)}<option value={w.id}>{w.nama}</option>{/each}
        </select>
      </label>

      <p class="text-xs text-stone-500">
        Harga per gram dihitung sistem. Pembelian ini sekaligus menambah stok
        dan mengurangi kas.
      </p>

      <div class="aksi-form"><Tombol jenis="kedua" onclick={() => bukaForm = false}>Batal</Tombol><Tombol type="submit">Simpan pembelian bean</Tombol></div>
    </form>
  {/if}

  {#if bukaStokAwal && data.peran === 'owner'}
    <form id="form-stok-awal-bean" method="POST" action="?/stokAwalBean" class="formulir-katalog flex flex-col gap-3 rounded-xl bg-white p-4
                                                   shadow-sm" use:enhance>
      <h2 class="font-semibold">Stok awal lot bean (tanpa kas)</h2>
      <p class="keterangan-halaman">Untuk bean yang sudah ada saat peralihan. Bean yang baru dibeli pakai Pembelian.</p>
      <Kolom label="Nama lot" name="nama" required placeholder="Gayo Wine Natural — Lot Juli" />
      <PilihVarian varian={data.varian} />
      <p class="text-xs text-stone-500">Varian belum ada? <a href="/katalog/bahan/varian" class="underline">Kelola varian</a></p>
      <Kolom label="Roaster" name="roaster" />
      <Kolom label="Proses" name="proses" placeholder="natural / washed / honey" />
      <Kolom label="Tanggal roast" name="tgl_roast" type="date" />
      <Kolom label="Berat hasil timbang (gram)" name="gram" type="number" step="0.1" min="0.1" required placeholder="750" />
      <Kolom label="Harga per gram (Rp)" name="harga_per_gram" type="number" step="0.01" min="0.01" required placeholder="295" />

      <p class="text-xs text-stone-500">
        Stok lot langsung bertambah sebesar berat timbangan. Kas tidak berubah karena
        bean ini sudah dibayar sebelum aplikasi dipakai.
      </p>

      <div class="aksi-form"><Tombol jenis="kedua" onclick={() => bukaStokAwal = false}>Batal</Tombol><Tombol type="submit">Simpan stok awal</Tombol></div>
    </form>
  {/if}

  <h2 class="mt-2 font-semibold text-stone-700">Lot bean</h2>
  <ul class="flex flex-col gap-2">
    {#each data.lot as l (l.id)}
      <li class="rounded-xl bg-white p-3 shadow-sm">
        <div class="flex items-baseline justify-between">
          <span class="font-medium text-stone-900">{l.nama}{#if !l.aktif}<span class="text-xs text-stone-500"> · nonaktif</span>{/if}</span>
          <span class="{l.stok < 0 ? 'text-red-600' : 'text-stone-600'} text-sm">
            {gram(l.stok)}
          </span>
        </div>
        <p class="text-xs text-stone-500">
          {l.varian_nama ?? 'tanpa varian'}{l.varian_jenis ? ` (${LABEL_JENIS[l.varian_jenis as JenisVarian]})` : ''} ·
          {l.roaster ?? '—'} · {l.proses ?? '—'} ·
          {l.harga_satuan ? `${rupiah(l.harga_satuan * 1000)}/kg` : 'harga belum diisi'}
        </p>
        {#if data.peran === 'owner'}
          <a href="/katalog/bahan/lot/{l.id}" class="tombol-tautan mt-1 inline-block text-sm">Ubah</a>
        {/if}
      </li>
    {/each}
  </ul>

  <div class="flex items-center justify-between gap-3"><h2 class="font-semibold">Bahan non-bean</h2><a href="/katalog/bahan/non-bean" class="tombol-tautan">Kelola bahan & harga →</a></div>
  <ul class="flex flex-col gap-2">
    {#each data.nonBean as b (b.id)}
      <li class="rounded-xl bg-white p-3 text-sm shadow-sm">
        <span class="font-medium text-stone-900">{b.nama}</span>
        <span class="text-stone-500"> · {b.harga_satuan === null ? 'Harga belum diisi' : `${hargaSatuan(b.harga_satuan)}/${b.satuan}`}</span>
      </li>
    {/each}
  </ul>
</section>
