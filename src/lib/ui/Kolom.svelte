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

<label class="kolom">
  <span>{label}</span>
  <input {name} {type} {required} {value} {...sisa} />
</label>

<style>
  .kolom { display: block; }
  .kolom > span { display: block; margin-bottom: 6px; font-size: 10px; font-weight: 700; text-transform: uppercase; letter-spacing: .04em; color: var(--tinta); }
  .kolom > input { width: 100%; }
</style>
