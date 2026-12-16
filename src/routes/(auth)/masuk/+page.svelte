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
  <div class="latar" aria-hidden="true">
    <span class="garis garis-1"></span><span class="garis garis-2"></span><span class="garis garis-3"></span>
    <img class="maskot maskot-girl" src="/maskot/maskot-girl.png" alt="" />
    <img class="maskot maskot-boy" src="/maskot/maskot-boy.png" alt="" />
  </div>
  <section class="area-masuk">
  <div class="form-masuk">
    <p class="sapaan">Toko buku &amp; kopi</p>
    <h1>Terang</h1>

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
  .halaman-masuk { position: relative; display: flex; flex-direction: column; justify-content: flex-end; min-height: 100dvh; background: var(--kertas); overflow: hidden; }
  .latar { position: absolute; inset: 0 0 auto; height: 52dvh; background: var(--mustard); border-bottom: var(--garis); overflow: hidden; }
  .garis { position: absolute; left: 0; right: 0; height: 14px; background: var(--sage); border-block: var(--garis); }
  .garis-1 { top: 18%; } .garis-2 { top: 30%; background: var(--khaki); } .garis-3 { top: 42%; }
  .maskot { position: absolute; bottom: -6px; height: 88%; width: auto; filter: drop-shadow(4px 4px 0 var(--tinta)); animation: maskot-naik 520ms var(--ease) both; }
  .maskot-girl { left: 6%; animation-delay: 80ms; }
  .maskot-boy { right: 6%; animation-delay: 160ms; }
  @keyframes maskot-naik { from { opacity: 0; transform: translateY(40px); } to { opacity: 1; transform: none; } }
  .area-masuk { position: relative; z-index: 1; width: 100%; max-width: 440px; margin: 0 auto; padding: 0 20px 32px; }
  .form-masuk { background: var(--putih); border: var(--garis); box-shadow: 6px 6px 0 0 var(--tinta); padding: 24px 20px; animation: muncul 420ms var(--ease) 200ms backwards; }
  .sapaan { font-family: var(--mono); font-size: 11px; font-weight: 700; text-transform: uppercase; letter-spacing: .04em; color: var(--kopi); }
  h1 { font-size: 40px; font-weight: 800; letter-spacing: -1.5px; line-height: 1; text-transform: uppercase; margin: 4px 0 24px; }
  form { gap: 18px; }
  form :global(.tombol) { width: 100%; min-height: 54px; font-size: 14px; }
</style>
