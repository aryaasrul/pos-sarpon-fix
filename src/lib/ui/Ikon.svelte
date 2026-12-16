<script lang="ts">
  import { ikon } from './ikon-data';
  let { nama, ukuran = 20, tebal = 2.5 }: { nama: string; ukuran?: number; tebal?: number } = $props();
  const node = $derived(ikon[nama] ?? ikon.kasir);
</script>

<svg
  class="ikon"
  width={ukuran}
  height={ukuran}
  viewBox="0 0 24 24"
  fill="none"
  stroke="currentColor"
  stroke-width={tebal}
  stroke-linecap="square"
  stroke-linejoin="miter"
  aria-hidden="true"
>
  {#each node as [tag, attr], i (i)}
    <svelte:element this={tag} {...attr} />
  {/each}
</svg>
