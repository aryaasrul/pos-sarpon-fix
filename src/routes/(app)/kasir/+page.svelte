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
  .halaman-kasir { padding-bottom: 110px; }
  .judul-kasir { display: flex; align-items: center; justify-content: space-between; gap: 12px; margin-bottom: 16px; }
  .judul-kasir h1 { margin: 0; }
  .status-shift {
    display: flex; align-items: center; gap: 8px; padding: 8px 12px; min-height: 40px;
    background: var(--putih); border: var(--garis); box-shadow: var(--bayangan);
    font-family: var(--mono); font-size: 11px; font-weight: 700; text-transform: uppercase;
    transition: transform var(--cepat) var(--ease), box-shadow var(--cepat) var(--ease), background-color var(--cepat) var(--ease);
  }
  .status-shift > span { width: 10px; height: 10px; background: var(--oranye); border: 2px solid var(--tinta); }
  .status-shift.aktif { background: var(--sage); }
  .status-shift.aktif > span { background: var(--tinta); }
  @media (hover: hover) { .status-shift:hover { transform: translate(-2px, -2px); box-shadow: var(--bayangan-naik); } }
  .status-shift:active { transform: translate(3px, 3px); box-shadow: var(--bayangan-tekan); }

  .ruang-kasir { margin-top: 14px; }
  .pencarian-menu {
    display: flex; align-items: center; gap: 10px; padding: 0 14px;
    background: var(--putih); border: var(--garis); box-shadow: var(--bayangan); color: var(--tinta);
    transition: box-shadow var(--cepat) var(--ease);
  }
  .pencarian-menu:focus-within { box-shadow: 4px 4px 0 0 var(--sage); }
  .pencarian-menu input { width: 100%; border: 0; background: transparent; min-height: 48px; padding: 0; font-size: 15px; box-shadow: none; }
  .pencarian-menu kbd { display: none; }

  .filter-menu { display: flex; align-items: center; gap: 8px; margin: 16px -4px 16px 0; padding: 0 4px 6px 0; overflow-x: auto; scrollbar-width: none; }
  .filter-menu button {
    flex-shrink: 0; min-height: 36px; padding: 6px 14px;
    background: var(--putih); color: var(--tinta); border: var(--garis);
    font-family: var(--mono); font-size: 11px; font-weight: 700; text-transform: uppercase;
    transition: background-color var(--cepat) var(--ease), color var(--cepat) var(--ease), transform var(--cepat) var(--ease);
  }
  @media (hover: hover) { .filter-menu button[aria-pressed='false']:hover { background: var(--mustard); } }
  .filter-menu button:active { transform: translateY(2px); }
  .filter-menu button[aria-pressed='true'] { background: var(--tinta); color: var(--mustard); }
  .filter-menu > span { display: none; }

  .daftar-menu { display: grid; grid-template-columns: 1fr; gap: 14px; }
  .daftar-menu > .keadaan-kosong { grid-column: 1 / -1; }
  .kartu-menu {
    display: flex; align-items: center; justify-content: space-between; gap: 10px; padding: 12px;
    background: var(--putih); border: var(--garis); box-shadow: var(--bayangan);
    transition: transform var(--cepat) var(--ease), box-shadow var(--cepat) var(--ease);
  }
  @media (hover: hover) { .kartu-menu:hover { transform: translate(-2px, -2px); box-shadow: var(--bayangan-naik); } }
  .kartu-menu:has(.pilih-produk:active) { transform: translate(3px, 3px); box-shadow: var(--bayangan-tekan); transition-duration: 90ms; }
  .pilih-produk { display: flex; align-items: center; gap: 14px; flex: 1; min-width: 0; text-align: left; }
  .pilih-produk:disabled .simbol-menu { background: var(--nonaktif); color: var(--placeholder); }
  .simbol-menu {
    display: grid; place-items: center; width: 56px; height: 56px; flex-shrink: 0;
    background: var(--sage); border: var(--garis); color: var(--tinta);
    transition: transform var(--sedang) var(--ease);
  }
  .kartu-menu:hover .simbol-menu { transform: rotate(-4deg); }
  .detail-menu { min-width: 0; }
  .nama-menu { display: block; font-size: 15px; font-weight: 700; line-height: 1.3; margin-bottom: 2px; overflow-wrap: anywhere; }
  .harga-menu { display: block; font-family: var(--mono); font-size: 13px; font-weight: 700; margin-top: 4px; }

  .jumlah-menu { display: flex; align-items: center; gap: 2px; flex-shrink: 0; }
  .jumlah-menu button {
    display: grid; place-items: center; width: 34px; height: 34px;
    background: var(--putih); border: var(--garis); font-family: var(--mono); font-size: 18px; font-weight: 700;
    transition: transform var(--cepat) var(--ease), background-color var(--cepat) var(--ease);
  }
  .jumlah-menu button:last-child { background: var(--sage); }
  .jumlah-menu button:not(:disabled):active { transform: scale(.88); }
  @media (hover: hover) { .jumlah-menu button:not(:disabled):hover { background: var(--mustard); } }
  .jumlah-menu button:disabled { background: var(--nonaktif); border-color: var(--placeholder); color: var(--placeholder); }
  .jumlah-menu span { font-family: var(--judul); font-size: 16px; font-weight: 800; min-width: 26px; text-align: center; }

  .dialog-pesanan {
    position: fixed; inset: auto 0 0; margin: 0 auto; width: 100%; max-width: 520px; max-height: 85dvh; overflow-y: auto;
    border: var(--garis); border-bottom: 0; background: var(--kertas); color: var(--tinta); padding: 0;
  }
  .panel-pesanan { padding: 10px 20px 24px; }
  .panel-pesanan::before { content: ''; display: block; width: 48px; height: 6px; margin: 0 auto 14px; background: var(--tinta); }
  .kepala-pesanan { display: flex; align-items: center; justify-content: space-between; border-bottom: var(--garis); padding-bottom: 14px; margin-bottom: 12px; }
  .kepala-pesanan h2 { font-family: var(--judul); font-size: 22px; font-weight: 800; text-transform: none; letter-spacing: -.3px; }
  .kepala-pesanan button {
    display: grid; place-items: center; width: 44px; height: 44px; font-size: 24px;
    background: var(--putih); border: var(--garis); box-shadow: var(--bayangan);
    transition: transform var(--cepat) var(--ease), box-shadow var(--cepat) var(--ease);
  }
  .kepala-pesanan button:active { transform: translate(3px, 3px); box-shadow: var(--bayangan-tekan); }
  .panel-pesanan :global(li button) { background: var(--putih); border: var(--garis); }
  .pembayaran { display: flex; flex-direction: column; gap: 16px; border-top: var(--garis); margin-top: 16px; padding-top: 20px; }
  .pembayaran :global(.tombol) { min-height: 54px; }
  .total-kosong { display: flex; justify-content: space-between; padding-top: 20px; font-family: var(--mono); font-size: 12px; font-weight: 700; text-transform: uppercase; }

  .ringkasan-pesanan {
    position: fixed; z-index: 90; bottom: calc(var(--navbar-height) + 26px + env(safe-area-inset-bottom)); left: 16px; right: 16px;
    display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 12px 14px;
    background: var(--tinta); color: var(--kertas); border: var(--garis); box-shadow: 5px 5px 0 0 var(--mustard);
    animation: panel-naik var(--sedang) var(--ease) backwards;
  }
  .ringkasan-pesanan p { font-family: var(--mono); font-size: 10px; font-weight: 700; text-transform: uppercase; color: var(--mustard); }
  .ringkasan-pesanan > div { min-width: 0; }
  .ringkasan-pesanan strong { display: block; font-size: clamp(16px, 6vw, 22px); font-weight: 800; overflow-wrap: anywhere; }
  .ringkasan-pesanan > button {
    padding: 10px 16px; min-height: 48px; flex-shrink: 0;
    background: var(--sage); color: var(--tinta); border: var(--garis); box-shadow: 3px 3px 0 0 var(--kertas);
    font-family: var(--mono); font-size: 13px; font-weight: 700; text-transform: uppercase;
    transition: transform var(--cepat) var(--ease), box-shadow var(--cepat) var(--ease);
  }
  @media (hover: hover) { .ringkasan-pesanan > button:hover { transform: translate(-2px, -2px); box-shadow: 5px 5px 0 0 var(--kertas); } }
  .ringkasan-pesanan > button:active { transform: translate(3px, 3px); box-shadow: none; }

  @media (min-width: 520px) {
    .daftar-menu { grid-template-columns: 1fr 1fr; }
    .dialog-pesanan { inset: 0; margin: auto; width: 90%; border-bottom: var(--garis); box-shadow: 7px 7px 0 0 var(--tinta); }
    .simbol-menu { width: 48px; height: 48px; }
  }
  @media (min-width: 900px) { .ringkasan-pesanan { left: 50%; right: auto; translate: -50% 0; width: calc(100% - 80px); max-width: 820px; } }
  @media (max-width: 359px) { .simbol-menu { width: 40px; height: 48px; } .pilih-produk { gap: 8px; } .ringkasan-pesanan > button { padding: 12px; font-size: 12px; } }
</style>
