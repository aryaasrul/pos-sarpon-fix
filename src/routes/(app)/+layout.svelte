<script lang="ts">
  import { page } from '$app/state';
  import Ikon from '$lib/ui/Ikon.svelte';
  let { data, children } = $props();

  const menu = $derived([
    { href: '/kasir', label: 'Kasir', ikon: 'orders-icon', aktif: page.url.pathname === '/kasir' },
    { href: '/katalog/produk', label: 'Katalog', ikon: 'database-icon', aktif: page.url.pathname.startsWith('/katalog') },
    { href: data.peran === 'owner' ? '/kas' : '/kas/tutup', label: 'Kas', ikon: 'kas', aktif: page.url.pathname === '/kas' || page.url.pathname.startsWith('/kas/') },
    { href: data.peran === 'owner' ? '/laporan' : '/riwayat', label: 'Laporan', ikon: 'laporan-icon', aktif: ['/laporan', '/riwayat'].some((r) => page.url.pathname.startsWith(r)) },
    { href: '/dashboard', label: 'Dashboard', ikon: 'dashboard-icon', aktif: ['/dashboard', '/stok', '/shift'].some((r) => page.url.pathname === r || page.url.pathname.startsWith(`${r}/`)) }
  ]);
</script>

<div class="aplikasi">
  <a class="lewati" href="#konten">Lewati ke konten</a>
  <main id="konten" class="konten-aplikasi" tabindex="-1">
    {@render children()}
  </main>

  <nav class="navigasi" aria-label="Menu utama">
    <ul>
      {#each menu as m (m.href)}
        <li>
          <a
            href={m.href}
            aria-label={m.label}
            aria-current={m.aktif ? 'page' : undefined}
          >
            {#if m.ikon === 'kas'}<Ikon nama="kas" ukuran={24} />{:else}<img src="/icons/{m.ikon}.svg" alt="" />{/if}<span class="label-navigasi">{m.label}</span>
          </a>
        </li>
      {/each}
    </ul>
  </nav>
</div>
