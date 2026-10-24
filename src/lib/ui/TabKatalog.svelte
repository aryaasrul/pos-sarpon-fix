<script lang="ts">
  let { aktif }: { aktif: 'produk' | 'bahan' | 'buku' } = $props();
  const tab = [
    { kunci: 'produk', href: '/katalog/produk', nama: 'Produk' },
    { kunci: 'bahan', href: '/katalog/bahan', nama: 'Bahan & bean' },
    { kunci: 'buku', href: '/katalog/buku', nama: 'Buku' }
  ] as const;
</script>

<nav class="tab-katalog" aria-label="Jenis katalog">
  {#each tab as t (t.kunci)}
    <a href={t.href} aria-current={aktif === t.kunci ? 'page' : undefined}>{t.nama}</a>
  {/each}
</nav>
