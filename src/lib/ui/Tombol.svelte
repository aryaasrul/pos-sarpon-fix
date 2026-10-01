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
    utama:  'bg-stone-900 text-white hover:bg-stone-700',
    kedua:  'bg-stone-100 text-stone-900 hover:bg-stone-200',
    bahaya: 'bg-red-600 text-white hover:bg-red-700'
  };
</script>

<button
  {type}
  {disabled}
  class="rounded-lg px-4 py-2.5 font-medium transition disabled:opacity-40 {gaya[jenis]}"
  {...sisa}
>
  {@render children()}
</button>
