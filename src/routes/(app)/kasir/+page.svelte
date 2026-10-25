<script lang="ts">
  import { enhance } from '$app/forms';
  import { beforeNavigate } from '$app/navigation';
  import type { SubmitFunction } from '@sveltejs/kit';
  import { siapkanPembayaran, type Pembayaran } from '$lib/domain/pembayaran';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import Ikon from '$lib/ui/Ikon.svelte';
  import { tick, untrack } from 'svelte';
  import { rupiah } from '$lib/domain/format';
  import {
    tambah, ubahQty, totalKeranjang, kunciBaris, bolehTambah, type BarisKeranjang
  } from '$lib/domain/keranjang';

  let { data, form } = $props();

  let isi = $state<BarisKeranjang[]>([]);
  let wadahId = $state(untrack(() => data.wadah[0]?.id ?? 0));
  let kunciIdem = $state(crypto.randomUUID());
  let pencarian = $state('');
  let filter = $state('semua');
  let mengirim = $state(false);
  let pending = $state<Pembayaran | null>(null);
  let pesanPembayaran = $state('');
  beforeNavigate(({ cancel }) => { if (pending) cancel(); });
  let dialogPesanan = $state<HTMLDialogElement>();
  let tombolProses = $state<HTMLButtonElement>();
  async function bukaPesanan() {
    await tick();
    dialogPesanan?.showModal();
  }
  const stokBuku = $derived(new Map(data.stokBuku.map((b) => [b.produk_id, b.stok])));
  const stokMenu = (m: (typeof data.menu)[number]): number | null => stokBuku.get(m.produk_id) ?? null;
  const qtyDiKeranjang = (m: (typeof data.menu)[number]) =>
    isi.find((b) => b.produkId === m.produk_id && b.bahanBeanId === m.bahan_bean_id)?.qty ?? 0;
  const bisaTambah = (m: (typeof data.menu)[number]) => bolehTambah(qtyDiKeranjang(m), stokMenu(m));
  const cocokFilter = (m: (typeof data.menu)[number]) =>
    filter === 'semua' ||
    (filter === 'bean' && m.bahan_bean_id !== null) ||
    (filter === 'buku' && stokBuku.has(m.produk_id)) ||
    (filter === 'lain' && m.bahan_bean_id === null && !stokBuku.has(m.produk_id));
  const menuTerlihat = $derived(data.menu.filter((m) =>
    `${m.produk_nama} ${m.bean_nama ?? ''}`.toLowerCase().includes(pencarian.toLowerCase()) && cocokFilter(m)
  ));
  const jumlahItem = $derived(isi.reduce((n, b) => n + b.qty, 0));

  const total = $derived(totalKeranjang(isi));

  function pilih(m: (typeof data.menu)[number]) {
    if (pending) return;
    if (!bisaTambah(m)) return;
    isi = tambah(isi, {
      produkId: m.produk_id,
      bahanBeanId: m.bahan_bean_id,
      nama: m.produk_nama,
      beanNama: m.bean_nama,
      harga: m.harga_jual
    });
  }

  const muatan = $derived(JSON.stringify(
    isi.map((b) => ({ produk_id: b.produkId, bahan_bean_id: b.bahanBeanId, qty: b.qty }))
  ));

  const kirimPembayaran: SubmitFunction = ({ formData, cancel }) => {
    if (mengirim) { cancel(); return; }
    pending = siapkanPembayaran(pending, muatan, wadahId, kunciIdem);
    formData.set('items', pending.items);
    formData.set('wadah_id', String(pending.wadahId));
    formData.set('kunci_idempotensi', pending.kunci);
    mengirim = true;
    pesanPembayaran = '';
    return async ({ result, update }) => {
      try {
        if (result.type === 'success' && result.data?.berhasil) {
          isi = [];
          pending = null;
          kunciIdem = crypto.randomUUID();
          dialogPesanan?.close();
          await update({ reset: false });
        } else if (result.type === 'failure' && result.data?.pastiDitolak === true) {
          pending = null;
          kunciIdem = crypto.randomUUID();
          await update({ reset: false });
        } else {
          // applyAction(error) akan mengganti halaman dan membuang snapshot.
          pesanPembayaran = 'Hasil pembayaran belum dapat dipastikan. Pesanan dikunci. Tekan Coba lagi untuk memeriksa atau menyimpan pesanan yang sama. Jangan muat ulang atau tinggalkan halaman.';
        }
      } finally { mengirim = false; }
    };
  };
</script>

<svelte:head><title>Kasir — Toko Terang</title></svelte:head>

<section class="halaman-kasir">
  <div class="judul-kasir">
    <h1>Kasir</h1>
    <a href="/shift" class="status-shift" class:aktif={data.adaShift}><span></span>{data.adaShift ? 'Shift terbuka' : 'Buka shift'}<Ikon nama="panah" ukuran={16} /></a>
  </div>

  {#if !data.adaShift}
    <Pesan>Belum ada shift terbuka. Buka shift dulu di menu Shift.</Pesan>
  {/if}

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  <div class="ruang-kasir">
  <div class="area-menu">
    <label class="pencarian-menu"><Ikon nama="cari" /><input type="search" bind:value={pencarian} placeholder="Cari produk atau bean…" aria-label="Cari produk atau bean" /><kbd>/</kbd></label>
    <div class="filter-menu" aria-label="Filter menu">
      {#each [{ nilai: 'semua', nama: 'Semua menu' }, { nilai: 'bean', nama: 'Dengan bean' }, { nilai: 'lain', nama: 'Menu lainnya' }, { nilai: 'buku', nama: 'Buku' }] as tab}
        <button type="button" aria-pressed={filter === tab.nilai} onclick={() => filter = tab.nilai}>{tab.nama}</button>
      {/each}
      <span>{menuTerlihat.length} pilihan</span>
    </div>
  <ul class="daftar-menu">
    {#each menuTerlihat as m (`${m.produk_id}-${m.bahan_bean_id ?? 0}`)}
      {@const baris = isi.find((b) => b.produkId === m.produk_id && b.bahanBeanId === m.bahan_bean_id)}
      <li class="kartu-menu">
        <button
          type="button"
          onclick={() => pilih(m)}
          disabled={pending !== null || !bisaTambah(m)}
          class="pilih-produk"
          aria-label="Tambah {m.produk_nama}{m.bean_nama ? ` — ${m.bean_nama}` : ''}"
        >
          <span class="simbol-menu"><Ikon nama={m.bahan_bean_id !== null ? 'kopi' : 'katalog'} ukuran={27} /></span>
          <span class="detail-menu">
          <span class="nama-menu">{m.produk_nama}</span>
          {#if m.bean_nama}
            <span class="block text-xs text-stone-500">{m.bean_nama}</span>
          {:else if stokBuku.has(m.produk_id)}<span class="block text-xs {stokMenu(m) === 0 ? 'text-red-600' : 'text-stone-500'}">{stokMenu(m) === 0 ? 'Stok habis' : `Stok ${stokMenu(m)}`}</span>
          {:else}<span class="block text-xs text-stone-500">Menu toko</span>
          {/if}
          <span class="harga-menu">{rupiah(m.harga_jual)}</span>
          </span>
        </button>
        <div class="jumlah-menu">
          <button type="button" aria-label="Kurangi {m.produk_nama}" disabled={!baris || pending !== null} onclick={() => { if (baris && !pending) isi = ubahQty(isi, kunciBaris(baris), baris.qty - 1); }}>−</button>
          <span aria-label="Jumlah {m.produk_nama}">{baris?.qty ?? 0}</span>
          <button type="button" disabled={pending !== null || !bisaTambah(m)} aria-label="Tambah {m.produk_nama}" onclick={() => pilih(m)}>+</button>
        </div>
      </li>
    {:else}
      <li class="keadaan-kosong"><Ikon nama="cari" ukuran={32} /><strong>{data.menu.length ? 'Menu tidak ditemukan' : 'Menu belum tersedia'}</strong>{data.menu.length ? 'Coba nama produk atau bean lainnya.' : 'Tambahkan produk dan resep melalui Katalog.'}</li>
    {/each}
  </ul>
  </div>

  </div>

  <dialog bind:this={dialogPesanan} class="dialog-pesanan" aria-labelledby="judul-pesanan" onclose={() => tombolProses?.focus()}>
    <div class="panel-pesanan">
      <div class="kepala-pesanan"><h2 id="judul-pesanan">Pesanan ({jumlahItem} item)</h2><button type="button" onclick={() => dialogPesanan?.close()} aria-label="Tutup pesanan">×</button></div>
    {#if isi.length > 0}
      <ul class="divide-y divide-stone-100">
        {#each isi as b (kunciBaris(b))}
          <li class="flex items-center gap-3 py-2">
            <div class="flex-1">
              <p class="font-medium text-stone-900">{b.nama}</p>
              {#if b.beanNama}
                <p class="text-xs text-stone-500">{b.beanNama}</p>
              {/if}
              <p class="text-sm text-stone-600">{rupiah(b.harga)}</p>
            </div>
            <div class="flex items-center gap-2">
              <button
                type="button" aria-label="Kurangi"
                disabled={pending !== null}
                class="size-8 rounded-lg bg-stone-100 font-bold"
                onclick={() => (isi = ubahQty(isi, kunciBaris(b), b.qty - 1))}
              >−</button>
              <span class="w-6 text-center font-medium">{b.qty}</span>
              <button
                type="button" aria-label="Tambah"
                disabled={pending !== null}
                class="size-8 rounded-lg bg-stone-100 font-bold"
                onclick={() => (isi = ubahQty(isi, kunciBaris(b), b.qty + 1))}
              >+</button>
            </div>
          </li>
        {/each}
      </ul>

      {#if pesanPembayaran}<Pesan jenis="galat">{pesanPembayaran}</Pesan>{/if}
      {#if form?.pesan && !form.berhasil}<Pesan jenis="galat">{form.pesan}</Pesan>{/if}
      <form method="POST" action="?/simpan" class="pembayaran" use:enhance={kirimPembayaran}>
        <input type="hidden" name="items" value={muatan} />
        <input type="hidden" name="kunci_idempotensi" value={kunciIdem} />

        <label class="block">
          <span class="mb-1 block text-sm font-medium text-stone-600">Bayar lewat</span>
          <select
            name="wadah_id" bind:value={wadahId}
            disabled={pending !== null}
            class="w-full rounded-lg border border-stone-300 px-3 py-2.5"
          >
            {#each data.wadah as w (w.id)}
              <option value={w.id}>{w.nama}</option>
            {/each}
          </select>
        </label>

        <div class="flex items-center justify-between text-lg font-bold">
          <span>Total</span><span>{rupiah(total)}</span>
        </div>

        <Tombol type="submit" disabled={mengirim || (!pending && (!data.adaShift || !data.wadah.length))}>{mengirim ? 'Menyimpan…' : pending ? 'Coba lagi' : 'Simpan transaksi'}<Ikon nama="panah" ukuran={18} /></Tombol>
      </form>
    {:else}
      <div class="keadaan-kosong"><Ikon nama="tas" ukuran={40} /><strong>Mulai dari menu favorit</strong>Pilih produk di daftar menu.<br />Pesananmu akan muncul di sini.</div>
      <div class="total-kosong"><span>Total pesanan</span><strong>{rupiah(0)}</strong></div>
    {/if}
    </div>
  </dialog>
  {#if isi.length > 0}
    <div class="ringkasan-pesanan"><div><p>Total</p><strong>{rupiah(total)}</strong></div><button bind:this={tombolProses} type="button" onclick={bukaPesanan}>Proses Pesanan</button></div>
  {/if}
</section>

<style>
  .halaman-kasir { padding-bottom: 100px; }
  .judul-kasir { display: flex; align-items: center; justify-content: space-between; gap: 12px; margin-bottom: 16px; }
  .judul-kasir h1 { margin: 0; }
  .status-shift { display: flex; align-items: center; gap: 8px; padding: 8px 14px; background: #f0f0f0; border-radius: 999px; font-size: 12px; min-height: 36px; }
  .status-shift > span { width: 6px; height: 6px; border-radius: 50%; background: #999; }
  .status-shift.aktif > span { background: #333; }
  .ruang-kasir { margin-top: 14px; }
  .pencarian-menu { display: flex; align-items: center; gap: 10px; padding: 0 14px; background: #e8e8e8; border-radius: 10px; color: #666; }
  .pencarian-menu input { width: 100%; border: 0; background: transparent; height: 46px; font-size: 15px; }
  .pencarian-menu kbd { display: none; }
  .filter-menu { display: flex; align-items: center; gap: 8px; margin: 14px 0 16px; overflow-x: auto; scrollbar-width: none; }
  .filter-menu button { flex-shrink: 0; border: 0; border-radius: 999px; padding: 8px 16px; font-size: 14px; color: #666; background: transparent; min-height: 36px; }
  .filter-menu button[aria-pressed='true'] { background: #000; color: #fff; }
  .filter-menu > span { display: none; }
  .daftar-menu { display: grid; grid-template-columns: 1fr; gap: 12px; }
  .daftar-menu > .keadaan-kosong { grid-column: 1 / -1; }
  .kartu-menu { display: flex; align-items: center; justify-content: space-between; gap: 10px; background: white; padding: 14px; border-radius: 10px; box-shadow: 0 2px 5px #0000000f; }
  .pilih-produk { display: flex; align-items: center; gap: 14px; flex: 1; min-width: 0; text-align: left; }
  .simbol-menu { display: grid; place-items: center; width: 64px; height: 64px; border-radius: 10px; background: #f0f0f0; color: #666; flex-shrink: 0; }
  .detail-menu { min-width: 0; }
  .nama-menu { display: block; font-size: 15px; font-weight: 600; line-height: 1.5; margin-bottom: 4px; overflow-wrap: anywhere; }
  .harga-menu { display: block; font-size: 14px; color: #666; margin-top: 4px; }
  .jumlah-menu { display: flex; align-items: center; gap: 4px; flex-shrink: 0; }
  .jumlah-menu button { width: 36px; min-height: 44px; font-size: 24px; background: transparent; }
  .jumlah-menu button:disabled { opacity: .3; }
  .jumlah-menu span { font-size: 16px; min-width: 22px; text-align: center; }
  .dialog-pesanan { position: fixed; inset: auto 0 0; margin: 0 auto; width: 100%; max-width: 520px; max-height: 85dvh; overflow-y: auto; border: 0; border-radius: 20px 20px 0 0; background: white; color: #000; padding: 0; }
  .dialog-pesanan::backdrop { background: rgb(0 0 0 / 45%); backdrop-filter: blur(4px); }
  .panel-pesanan { padding: 20px; }
  .kepala-pesanan { display: flex; align-items: center; justify-content: space-between; border-bottom: 1px solid #e8e8e8; padding-bottom: 16px; margin-bottom: 12px; }
  .kepala-pesanan h2 { font-size: 17px; font-weight: 600; }
  .kepala-pesanan button { min-width: 44px; min-height: 44px; font-size: 24px; }
  .pembayaran { display: flex; flex-direction: column; gap: 16px; border-top: 1px solid #e8e8e8; margin-top: 16px; padding-top: 20px; }
  .total-kosong { display: flex; justify-content: space-between; padding-top: 20px; font-size: 14px; }
  .ringkasan-pesanan { position: fixed; z-index: 90; bottom: calc(100px + env(safe-area-inset-bottom)); left: 16px; right: 16px; display: flex; align-items: center; justify-content: space-between; gap: 12px; background: rgb(10 10 10 / 52%); backdrop-filter: blur(44px) saturate(190%) brightness(1.06); border: 1px solid rgb(255 255 255 / 13%); border-radius: 18px; padding: 12px 14px; color: white; box-shadow: 0 8px 32px rgb(0 0 0 / 38%); }
  .ringkasan-pesanan p { font-size: 12px; opacity: .55; }
  .ringkasan-pesanan strong { font-size: 20px; }
  .ringkasan-pesanan > button { padding: 12px 20px; background: rgb(255 255 255 / 92%); color: black; font-size: 15px; font-weight: 600; min-height: 48px; border-radius: 10px; flex-shrink: 0; }
  @media (min-width: 520px) { .daftar-menu { grid-template-columns: 1fr 1fr; } .dialog-pesanan { inset: 0; margin: auto; width: 90%; border-radius: 20px; } .simbol-menu { width: 48px; height: 48px; } }
  @media (min-width: 900px) { .ringkasan-pesanan { left: 50%; right: auto; transform: translateX(-50%); width: calc(100% - 80px); max-width: 820px; } }
  @media (max-width: 359px) { .simbol-menu { width: 40px; height: 48px; } .pilih-produk { gap: 8px; } .ringkasan-pesanan > button { padding: 12px; font-size: 13px; } }
</style>
