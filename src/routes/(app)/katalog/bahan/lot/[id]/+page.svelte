<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import PilihVarian from '$lib/ui/PilihVarian.svelte';

  let { data, form } = $props();
</script>

<svelte:head><title>Ubah lot — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div>
    <a href="/katalog/bahan" class="tombol-tautan">← Bahan & bean</a>
    <h1 class="mt-2 text-xl font-bold text-stone-900">Ubah lot bean</h1>
    <p class="keterangan-halaman">
      Perubahan harga berlaku mulai hari ini; transaksi yang sudah terjadi tidak berubah.
      Stok tidak diubah di sini — pakai opname.
    </p>
  </div>

  {#if form?.pesan}<Pesan jenis="galat">{form.pesan}</Pesan>{/if}

  <form id="form-ubah-lot" method="POST" class="formulir-katalog flex flex-col gap-3 rounded-xl bg-white p-4 shadow-sm"
        use:enhance={() => async ({ update }) => update({ reset: false })}>
    <input type="hidden" name="id" value={data.lot.id} />
    <Kolom label="Nama lot" name="nama" required value={data.lot.nama} />
    <PilihVarian varian={data.varian} terpilih={data.lot.varian_id} />
    <p class="text-xs text-stone-500">Belum ada di daftar? <a href="/katalog/bahan/varian" class="underline">Kelola varian</a></p>
    <Kolom label="Roaster" name="roaster" value={data.lot.roaster ?? ''} />
    <Kolom label="Proses" name="proses" value={data.lot.proses ?? ''} placeholder="natural / washed / honey" />
    <Kolom label="Tanggal roast" name="tgl_roast" type="date" value={data.lot.tgl_roast ?? ''} />
    <Kolom label="Harga per gram (Rp)" name="harga_per_gram" type="number" step="any" min="0.0001" required
           value={data.lot.harga_satuan ?? ''} />
    <label class="flex items-center gap-2 text-sm text-stone-700">
      <input type="checkbox" name="aktif" checked={data.lot.aktif} /> Aktif (bisa dijual di Kasir)
    </label>
    <div class="aksi-form"><a href="/katalog/bahan" class="tombol-tautan">Batal</a><Tombol type="submit">Simpan perubahan</Tombol></div>
  </form>
</section>
