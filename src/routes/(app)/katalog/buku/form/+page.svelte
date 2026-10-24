<script lang="ts">
  import { enhance } from '$app/forms';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';

  let { data, form } = $props();
  let mengirim = $state(false);
  let galatKoneksi = $state('');
  const nilai = (k: string, awal: string | number | null | undefined) => form?.nilai?.[k] ?? (awal ?? '');
</script>

<svelte:head><title>{data.buku ? 'Ubah buku' : 'Tambah buku'} — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <a href="/katalog/buku" class="text-sm text-stone-500">← Buku</a>
  <h1 class="text-xl font-bold text-stone-900">{data.buku ? `Ubah ${data.buku.judul}` : 'Tambah buku'}</h1>

  {#if galatKoneksi}<Pesan jenis="galat">{galatKoneksi}</Pesan>{/if}
  {#if form?.pesan}<Pesan>{form.pesan}</Pesan>{/if}

  <form method="POST" class="formulir-katalog flex flex-col gap-4 rounded-xl bg-white"
        use:enhance={() => {
          mengirim = true;
          galatKoneksi = '';
          return async ({ result, update }) => {
            try {
              if (result.type === 'error') {
                galatKoneksi = 'Koneksi terputus, hasil penyimpanan belum pasti. Periksa daftar buku sebelum menyimpan lagi supaya tidak ada buku ganda.';
              } else {
                await update();
              }
            } finally { mengirim = false; }
          };
        }}>
    <input type="hidden" name="id" value={data.buku?.bahan_id ?? ''} />
    {#key form?.nilai?.judul ?? data.buku?.bahan_id ?? 'baru'}
      <Kolom label="Judul" name="judul" required value={nilai('judul', data.buku?.judul)} placeholder="Contoh: Atomic Habits" />
      <Kolom label="Penulis (opsional)" name="penulis" value={nilai('penulis', data.buku?.penulis)} />
      <Kolom label="ISBN (opsional)" name="isbn" inputmode="numeric" value={nilai('isbn', data.buku?.isbn)} />
      <Kolom label="Harga jual (Rp)" name="harga_jual" type="number" inputmode="numeric" min="0" step="any" required
             value={nilai('harga_jual', data.buku?.harga_jual)} />
      <Kolom label={data.buku ? 'Harga beli baru (Rp), kosongkan bila tidak berubah' : 'Harga beli (Rp)'}
             name="harga_beli" type="number" inputmode="numeric" min="0" step="any" required={!data.buku}
             value={nilai('harga_beli', '')} />
    {/key}
    <div class="aksi-form">
      <a href="/katalog/buku" class="tombol-tautan">Batal</a>
      <Tombol type="submit" disabled={mengirim}>{mengirim ? 'Menyimpan…' : 'Simpan buku'}</Tombol>
    </div>
  </form>
</section>
