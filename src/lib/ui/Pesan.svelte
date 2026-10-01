<script lang="ts">
  let { jenis = 'galat', children }: {
    jenis?: 'galat' | 'sukses';
    children: import('svelte').Snippet;
  } = $props();
</script>

<p class="rounded-lg px-3 py-2 text-sm
          {jenis === 'galat' ? 'bg-red-50 text-red-700' : 'bg-green-50 text-green-700'}">
  {@render children()}
</p>
