<script lang="ts">
  let {
    jenis = 'utama',
    type = 'button',
    disabled = false,
    children,
    ...sisa
  }: {
    jenis?: 'utama' | 'kedua' | 'bahaya' | 'uang';
    type?: 'button' | 'submit';
    disabled?: boolean;
    children: import('svelte').Snippet;
    [k: string]: unknown;
  } = $props();
</script>

<button {type} {disabled} class="tombol tombol-{jenis}" {...sisa}>
  {@render children()}
</button>

<style>
  .tombol-utama { background: var(--tinta); color: var(--kertas); border-color: var(--tinta); box-shadow: 4px 4px 0 0 var(--sage); }
  .tombol-kedua { background: var(--putih); color: var(--tinta); }
  .tombol-bahaya { background: var(--oranye); color: var(--tinta); }
  .tombol-uang { background: var(--sage); color: var(--tinta); }
  @media (hover: hover) {
    .tombol-utama:not(:disabled):hover { box-shadow: 6px 6px 0 0 var(--sage); }
    .tombol-kedua:not(:disabled):hover { background: var(--mustard); }
  }
  .tombol-utama:not(:disabled):active { box-shadow: 1px 1px 0 0 var(--sage); }
  .tombol:disabled { background: var(--nonaktif); color: var(--placeholder); border-color: var(--placeholder); box-shadow: none; }
</style>
