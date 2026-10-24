<script lang="ts">
  import { enhance } from '$app/forms';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah } from '$lib/domain/format';

  let { data, form } = $props();
  let mengirim = $state(false);
  let galatKoneksi = $state('');
  // Setelah gagal, pakai kunci yang dikembalikan server agar retry satu pembelian
  // yang sama; setelah sukses halaman dimuat ulang dengan kunci baru.
  const kunci = $derived(form?.kunci || data.kunci);
</script>

<svelte:head><title>Beli buku — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <a href="/katalog/buku" class="text-sm text-stone-500">← Buku</a>
  <div>
    <h1 class="text-xl font-bold text-stone-900">Beli buku</h1>
    <p class="text-sm text-stone-600">{data.buku.judul} · stok sekarang {data.buku.stok} · harga jual {rupiah(data.buku.harga_jual)}</p>
  </div>

  {#if galatKoneksi}<Pesan jenis="galat">{galatKoneksi}</Pesan>{/if}
  {#if form?.pesan}<Pesan>{form.pesan}</Pesan>{/if}

  <form method="POST" class="formulir-katalog flex flex-col gap-4 rounded-xl bg-white"
        use:enhance={() => {
          mengirim = true;
          galatKoneksi = '';
          return async ({ result, update }) => {
            try {
              if (result.type === 'error') {
                galatKoneksi = 'Koneksi terputus, hasil pencatatan belum pasti. Jangan muat ulang halaman. Tekan "Catat pembelian" lagi: kunci yang sama mencegah pembelian ganda.';
              } else {
                await update();
              }
            } finally { mengirim = false; }
          };
        }}>
    <input type="hidden" name="buku_id" value={data.buku.bahan_id} />
    <input type="hidden" name="kunci" value={kunci} />
    <Kolom label="Jumlah eksemplar" name="jumlah" type="number" inputmode="numeric" min="1" step="1" required value={form?.nilai?.jumlah ?? ''} />
    <Kolom label="Total harga (Rp)" name="harga_total" type="number" inputmode="numeric" min="0" step="any" required value={form?.nilai?.harga_total ?? ''} />
    <label><span class="mb-1 block text-sm font-medium">Dibayar dari</span>
      <select name="wadah_id" required class="w-full rounded-lg border border-stone-300 px-3">
        {#each data.wadah as w (w.id)}
          <option value={w.id} selected={String(w.id) === form?.nilai?.wadah_id}>{w.nama}</option>
        {/each}
      </select>
    </label>
    <p class="text-xs text-stone-600">Menambah stok, memperbarui harga beli (total ÷ jumlah), dan mengurangi saldo wadah yang dipilih.</p>
    <div class="aksi-form">
      <a href="/katalog/buku" class="tombol-tautan">Batal</a>
      <Tombol type="submit" disabled={mengirim}>{mengirim ? 'Menyimpan…' : 'Catat pembelian'}</Tombol>
    </div>
  </form>
</section>
