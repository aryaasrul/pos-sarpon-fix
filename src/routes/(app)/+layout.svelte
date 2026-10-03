<script lang="ts">
  import { page } from '$app/state';
  let { data, children } = $props();

  const menu = [
    { href: '/kasir',          label: 'Kasir',   owner: false },
    { href: '/kas',            label: 'Kas',     owner: false },
    { href: '/katalog/produk', label: 'Katalog', owner: false },
    { href: '/stok',           label: 'Stok',    owner: false },
    { href: '/riwayat',        label: 'Riwayat', owner: false },
    { href: '/laporan',        label: 'Laporan', owner: true  },
    { href: '/shift',          label: 'Shift',   owner: false }
  ];

  const terlihat = $derived(menu.filter((m) => !m.owner || data.peran === 'owner'));
</script>

<div class="flex min-h-dvh flex-col bg-stone-50 font-sans">
  <main class="flex-1 pb-20">
    {@render children()}
  </main>

  <nav class="fixed inset-x-0 bottom-0 border-t border-stone-200 bg-white
              pb-[env(safe-area-inset-bottom)]">
    <ul class="mx-auto flex max-w-lg">
      {#each terlihat as m (m.href)}
        <li class="flex-1">
          <a
            href={m.href}
            class="block py-3 text-center text-sm font-medium
                   {page.url.pathname.startsWith(m.href)
                     ? 'text-stone-900'
                     : 'text-stone-400'}"
          >
            {m.label}
          </a>
        </li>
      {/each}
    </ul>
  </nav>
</div>
