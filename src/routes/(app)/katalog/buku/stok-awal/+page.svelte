<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';

  let { data, form } = $props();
  let mengirim = $state(false);
  let galatKoneksi = $state('');
  const terbuka = $derived(data.buku.filter((b) => !b.adaRiwayat).length);
</script>

<svelte:head><title>Stok awal buku — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <a href="/katalog/buku" class="text-sm text-stone-500">← Buku</a>
  <div>
    <h1 class="text-xl font-bold text-stone-900">Stok awal buku</h1>
    <p class="keterangan-halaman">
      Isi jumlah hasil hitung fisik saat peralihan. Kotak kosong atau 0 dilewati. Kas tidak berubah.
      Buku yang sudah punya riwayat stok terkunci; ubah stoknya lewat opname.
    </p>
  </div>

  {#if galatKoneksi}<Pesan jenis="galat">{galatKoneksi}</Pesan>{/if}
  {#if form?.pesan}<Pesan jenis="galat">{form.pesan}</Pesan>{/if}

  {#if data.buku.length === 0}
    <Pesan>Belum ada buku aktif.</Pesan>
  {:else}
    <form method="POST" class="flex flex-col gap-3"
          use:enhance={() => {
            mengirim = true;
            galatKoneksi = '';
            return async ({ result, update }) => {
              try {
                if (result.type === 'error') {
                  galatKoneksi = 'Koneksi terputus, hasil penyimpanan belum pasti. Muat ulang halaman ini: buku yang sudah tersimpan akan tampil terkunci.';
                } else {
                  await update({ reset: false });
                }
              } finally { mengirim = false; }
            };
          }}>
      <ul class="flex flex-col gap-2">
        {#each data.buku as b (b.bahan_id)}
          <li class="flex items-center justify-between gap-3 rounded-xl bg-white p-3 shadow-sm {b.adaRiwayat ? 'opacity-60' : ''}">
            <label for="jumlah_{b.bahan_id}" class="min-w-0">
              <span class="block font-medium text-stone-900">{b.judul}</span>
              <span class="block text-xs text-stone-500">{b.penulis ?? '—'}</span>
            </label>
            {#if b.adaRiwayat}
              <span class="shrink-0 text-right text-xs text-stone-600">Stok {b.stok}<br />pakai opname</span>
            {:else}
              <input id="jumlah_{b.bahan_id}" name="jumlah_{b.bahan_id}" type="number" min="0" step="1"
                     inputmode="numeric" placeholder="0"
                     class="w-20 shrink-0 rounded-lg border border-stone-300 px-3 py-2 text-right" />
            {/if}
          </li>
        {/each}
      </ul>

      {#if terbuka > 0}
        <div class="aksi-form">
          <Tombol type="submit" disabled={mengirim}>{mengirim ? 'Menyimpan…' : 'Simpan stok awal'}</Tombol>
        </div>
      {:else}
        <Pesan>Semua buku sudah punya riwayat stok. Ubah stok lewat opname.</Pesan>
      {/if}
    </form>
  {/if}
</section>
