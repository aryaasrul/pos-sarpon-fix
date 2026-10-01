<script lang="ts">
  let {
    label,
    name,
    type = 'text',
    value = '',
    required = false,
    ...sisa
  }: {
    label: string; name: string; type?: string;
    value?: string | number; required?: boolean; [k: string]: unknown;
  } = $props();
</script>

<label class="block">
  <span class="mb-1 block text-sm font-medium text-stone-600">{label}</span>
  <input
    {name} {type} {required} {value}
    class="w-full rounded-lg border border-stone-300 px-3 py-2.5
           focus:border-stone-900 focus:outline-none"
    {...sisa}
  />
</label>
