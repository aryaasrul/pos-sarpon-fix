<script lang="ts">
  let {
    jenis = 'utama',
    type = 'button',
    disabled = false,
    children,
    ...sisa
  }: {
    jenis?: 'utama' | 'kedua' | 'bahaya';
    type?: 'button' | 'submit';
    disabled?: boolean;
    children: import('svelte').Snippet;
    [k: string]: unknown;
  } = $props();

  const gaya = {
    utama:  'bg-black text-white hover:bg-stone-800',
    kedua:  'border border-stone-300 bg-white text-stone-900 hover:bg-stone-100',
    bahaya: 'bg-red-600 text-white hover:bg-red-700'
  };
</script>

<button
  {type}
  {disabled}
  class="inline-flex min-h-11 items-center justify-center gap-2 rounded-[10px] px-5 py-3 text-sm font-medium transition disabled:opacity-40 {gaya[jenis]}"
  {...sisa}
>
  {@render children()}
</button>
