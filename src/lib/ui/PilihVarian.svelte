<script lang="ts">
  import type { Varian } from '$lib/domain/varian-bean';

  let { varian, terpilih = null, name = 'varian_id', label = 'Varian bean' }: {
    varian: Varian[]; terpilih?: number | null; name?: string; label?: string;
  } = $props();
</script>

<label class="block">
  <span class="mb-1 block text-sm font-medium text-stone-600">{label}</span>
  <select {name} required class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
    <option value="" disabled selected={terpilih === null}>Pilih varian…</option>
    {#each varian as v (v.id)}
      <option value={v.id} selected={v.id === terpilih}>{v.nama}{v.aktif ? '' : ' (nonaktif)'}</option>
    {/each}
  </select>
</label>
