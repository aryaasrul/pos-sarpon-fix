<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';

  let { form } = $props();
  let mengirim = $state(false);
</script>

<svelte:head><title>Masuk — Toko Terang</title></svelte:head>

<main class="mx-auto flex min-h-dvh max-w-sm flex-col justify-center gap-6 p-6">
  <h1 class="text-2xl font-bold text-stone-900">Toko Terang</h1>

  <form
    method="POST"
    class="flex flex-col gap-4"
    use:enhance={() => {
      mengirim = true;
      return async ({ update }) => { await update(); mengirim = false; };
    }}
  >
    <Kolom label="Email" name="email" type="email" required value={form?.email ?? ''} />
    <Kolom label="Kata sandi" name="sandi" type="password" required />

    {#if form?.pesan}
      <Pesan>{form.pesan}</Pesan>
    {/if}

    <Tombol type="submit" disabled={mengirim}>
      {mengirim ? 'Memproses…' : 'Masuk'}
    </Tombol>
  </form>
</main>
