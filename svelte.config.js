import adapter from '@sveltejs/adapter-vercel';
import { vitePreprocess } from '@sveltejs/vite-plugin-svelte';

export default {
  preprocess: vitePreprocess(),
  kit: {
    adapter: adapter(),
    // Content-Security-Policy dikelola SvelteKit (bukan vercel.json), karena SvelteKit
    // menyisipkan script inline untuk hydration dan memberinya nonce/hash otomatis.
    // Direktif disamakan dengan CSP aplikasi lama, tanpa cdn.jsdelivr.net yang tidak dipakai.
    // style-src 'unsafe-inline' dipertahankan: transisi Svelte menulis <style> inline.
    csp: {
      mode: 'auto',
      directives: {
        'default-src': ['self'],
        'script-src': ['self'],
        'style-src': ['self', 'unsafe-inline'],
        'img-src': ['self', 'data:'],
        'font-src': ['self', 'data:'],
        'connect-src': ['self', 'https://*.supabase.co', 'wss://*.supabase.co'],
        'frame-ancestors': ['none'],
        'base-uri': ['self'],
        'form-action': ['self']
      }
    }
  }
};
