<script lang="ts">
  import { rupiah, tanggalSingkat } from '$lib/domain/format';
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  let { data, form } = $props();
  let mengirim = $state(false);
</script>

<svelte:head><title>Riwayat — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-3 p-4">
  <header><p class="label-kecil">Catatan penjualan</p><h1 class="text-xl font-bold text-stone-900">Riwayat transaksi</h1><p class="keterangan-halaman">Telusuri pesanan yang sudah dicatat beserta pembayarannya.</p></header>

  {#if form?.pesan}<Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>{/if}

  {#if data.transaksi.length === 0}
    <div class="keadaan-kosong"><strong>Belum ada transaksi</strong>Pesanan yang disimpan dari <a href="/kasir" class="underline">Kasir</a> akan muncul di sini.</div>
  {/if}

  <ul class="flex flex-col gap-2">
    {#each data.transaksi as t (t.id)}
      <li class="rounded-xl bg-white p-3 shadow-sm
                 {t.dibatalkan_pada ? 'opacity-50' : ''}">
        <div class="flex items-baseline justify-between">
          <span class="font-medium text-stone-900">{t.nomor}</span>
          <span class="font-semibold">{rupiah(t.total)}</span>
        </div>
        <p class="text-xs text-stone-500">
          {tanggalSingkat(t.terjadi_pada)} · {t.kas_wadah?.nama ?? '—'}
          {#if t.dibatalkan_pada} · <span class="text-red-600">dibatalkan</span>{/if}
        </p>
        {#if data.owner && !t.dibatalkan_pada}
          <details class="mt-3" open={form?.transaksiId === t.id && !form?.berhasil}>
            <summary class="cursor-pointer text-sm text-red-700">Batalkan transaksi {t.nomor}</summary>
            <form method="POST" action="?/batalkan" class="mt-3 flex flex-col gap-3" use:enhance={({ cancel }) => {
              if (mengirim) { cancel(); return; }
              mengirim = true;
              return async ({ update }) => { try { await update({ reset: false }); } finally { mengirim = false; } };
            }}>
              <input type="hidden" name="transaksi_id" value={t.id} />
              <Kolom label="Alasan pembatalan" name="alasan" required value={form?.transaksiId === t.id && 'alasan' in form && typeof form.alasan === 'string' ? form.alasan : ''} />
              <label class="flex items-start gap-2 text-sm">
                <input type="checkbox" name="konfirmasi" value="ya" required class="mt-1" />
                <span>Saya ingin membatalkan {t.nomor} senilai {rupiah(t.total)}. Stok dan kas akan dikoreksi; catatan transaksi tetap disimpan.</span>
              </label>
              <Tombol type="submit" jenis="bahaya" disabled={mengirim}>{mengirim ? 'Memproses…' : 'Konfirmasi pembatalan'}</Tombol>
            </form>
          </details>
        {/if}
      </li>
    {/each}
  </ul>
</section>
