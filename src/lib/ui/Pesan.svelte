<script lang="ts">
  import Ikon from './Ikon.svelte';
  let { jenis = 'galat', children }: {
    jenis?: 'galat' | 'sukses';
    children: import('svelte').Snippet;
  } = $props();
</script>

<p class="pesan pesan-{jenis}" role={jenis === 'galat' ? 'alert' : 'status'}>
  <span class="blok-ikon"><Ikon nama={jenis === 'galat' ? 'peringatan' : 'centang'} ukuran={22} /></span>
  <span class="isi">{@render children()}</span>
</p>

<style>
  .pesan { display: flex; align-items: stretch; border: var(--garis); font-family: var(--mono); font-size: 12px; font-weight: 700; line-height: 1.5; animation: geser-turun var(--sedang) var(--ease) both; }
  .blok-ikon { display: grid; place-items: center; flex-shrink: 0; width: 48px; border-right: var(--garis); }
  .isi { padding: 12px 14px; }
  .pesan-galat { background: var(--putih); box-shadow: 4px 4px 0 0 var(--oranye); }
  .pesan-galat .blok-ikon { background: var(--oranye); }
  .pesan-sukses { background: var(--tinta); color: var(--kertas); box-shadow: 4px 4px 0 0 var(--sage); }
  .pesan-sukses .blok-ikon { background: var(--sage); color: var(--tinta); border-color: var(--tinta); }
</style>
