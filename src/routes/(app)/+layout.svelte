<script lang="ts">
  import { page } from '$app/state';
  import { onNavigate } from '$app/navigation';
  import Ikon from '$lib/ui/Ikon.svelte';
  let { data, children } = $props();

  const menu = $derived([
    { href: '/kasir', label: 'Kasir', ikon: 'kasir', aktif: page.url.pathname === '/kasir' },
    { href: '/katalog/produk', label: 'Katalog', ikon: 'katalog', aktif: page.url.pathname.startsWith('/katalog') },
    { href: data.peran === 'owner' ? '/kas' : '/kas/tutup', label: 'Kas', ikon: 'kas', aktif: page.url.pathname === '/kas' || page.url.pathname.startsWith('/kas/') },
    { href: data.peran === 'owner' ? '/laporan' : '/riwayat', label: 'Laporan', ikon: 'laporan', aktif: ['/laporan', '/riwayat'].some((r) => page.url.pathname.startsWith(r)) },
    { href: '/dashboard', label: 'Dashboard', ikon: 'dasbor', aktif: ['/dashboard', '/stok', '/shift'].some((r) => page.url.pathname === r || page.url.pathname.startsWith(`${r}/`)) }
  ]);
  const indeksAktif = $derived(menu.findIndex((m) => m.aktif));

  // Perpindahan halaman halus (View Transitions API); browser lama tetap pindah biasa.
  onNavigate((navigasi) => {
    if (!document.startViewTransition || navigasi.from?.url.pathname === navigasi.to?.url.pathname) return;
    return new Promise((selesai) => {
      document.startViewTransition(async () => {
        selesai();
        await navigasi.complete;
      });
    });
  });
</script>

<div class="aplikasi">
  <a class="lewati" href="#konten">Lewati ke konten</a>
  <main id="konten" class="konten-aplikasi" tabindex="-1">
    {@render children()}
  </main>

  <nav class="navigasi" aria-label="Menu utama" style="--jumlah: {menu.length}; --indeks: {Math.max(indeksAktif, 0)}">
    <span class="indikator" class:tersembunyi={indeksAktif < 0} aria-hidden="true"></span>
    <ul>
      {#each menu as m (m.href)}
        <li>
          <a href={m.href} aria-label={m.label} aria-current={m.aktif ? 'page' : undefined}>
            <Ikon nama={m.ikon} ukuran={24} />
            <span class="label-navigasi">{m.label}</span>
          </a>
        </li>
      {/each}
    </ul>
  </nav>
</div>

<style>
  .konten-aplikasi { view-transition-name: konten; }

  .navigasi {
    position: fixed; z-index: 100; left: 0; right: 0; bottom: 0;
    height: calc(var(--navbar-height) + env(safe-area-inset-bottom));
    padding-bottom: env(safe-area-inset-bottom);
    background: var(--putih); border-top: var(--garis);
    view-transition-name: navigasi;
  }
  .navigasi ul { position: relative; display: grid; grid-template-columns: repeat(var(--jumlah), 1fr); height: var(--navbar-height); }
  .navigasi li { min-width: 0; }

  /* Tab terangkat: blok mustard keluar dari atas navbar dan meluncur ke menu aktif */
  .indikator {
    position: absolute; z-index: 0; top: -18px; left: 0;
    width: calc(100% / var(--jumlah)); height: calc(var(--navbar-height) + 4px);
    padding: 0 5px; box-sizing: border-box;
    transform: translateX(calc(var(--indeks) * 100%));
    transition: transform var(--sedang) var(--ease), opacity var(--cepat) var(--ease);
    pointer-events: none;
  }
  .indikator::before {
    content: ''; display: block; height: 100%;
    background: var(--mustard); border: var(--garis); box-shadow: var(--bayangan);
  }
  .indikator.tersembunyi { opacity: 0; }

  .navigasi a {
    position: relative; z-index: 1; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px;
    height: 100%; min-width: 0; color: var(--kopi);
    transition: color var(--sedang) var(--ease);
  }
  .navigasi a :global(.ikon) { transform: translateY(6px); transition: transform var(--sedang) var(--ease); }
  .label-navigasi {
    font-family: var(--mono); font-size: 9px; font-weight: 700; text-transform: uppercase; letter-spacing: .02em;
    transform: translateY(6px); transition: transform var(--sedang) var(--ease), letter-spacing var(--sedang) var(--ease);
    white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 100%;
  }
  .navigasi a[aria-current='page'] { color: var(--tinta); }
  .navigasi a[aria-current='page'] :global(.ikon),
  .navigasi a[aria-current='page'] .label-navigasi { transform: translateY(-10px); }
  .navigasi a[aria-current='page'] .label-navigasi { letter-spacing: -.02em; }
  @media (hover: hover) {
    .navigasi a:not([aria-current='page']):hover { color: var(--tinta); }
    .navigasi a:not([aria-current='page']):hover :global(.ikon) { transform: translateY(2px) scale(1.08); }
  }
  .navigasi a:active :global(.ikon) { transform: translateY(8px) scale(.92); transition-duration: 90ms; }
  .navigasi a:focus-visible { outline-offset: -6px; }

  @media (min-width: 900px) {
    .navigasi { left: 50%; right: auto; transform: translateX(-50%); width: 820px; border: var(--garis); border-bottom: 0; }
  }
</style>
