<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';

  let { form } = $props();
  let mengirim = $state(false);
</script>

<svelte:head><title>Masuk — Toko Terang</title></svelte:head>

<main class="halaman-masuk">
  <section class="area-masuk">
  <div class="form-masuk">
    <h1>Toko Terang</h1>

  <form
    method="POST"
    class="flex flex-col gap-4"
    use:enhance={() => {
      mengirim = true;
      return async ({ update }) => { await update(); mengirim = false; };
    }}
  >
    <Kolom label="Email" name="email" type="email" autocomplete="username" placeholder="nama@email.com" required value={form?.email ?? ''} />
    <Kolom label="Kata sandi" name="sandi" type="password" autocomplete="current-password" placeholder="Masukkan kata sandi" required />

    {#if form?.pesan}
      <Pesan>{form.pesan}</Pesan>
    {/if}

    <Tombol type="submit" disabled={mengirim}>
      {mengirim ? 'Memproses…' : 'Masuk'}
    </Tombol>
  </form>
  </div>
  </section>
</main>

<style>
  .halaman-masuk { display: grid; place-items: center; min-height: 100dvh; padding: 20px; background: #fff; }
  .area-masuk { width: 100%; max-width: 420px; }
  .form-masuk { width: 100%; }
  h1 { font-size: 28px; font-weight: 700; margin-bottom: 40px; }
  form { gap: 20px; }
</style>
