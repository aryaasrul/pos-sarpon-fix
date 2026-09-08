# Tahap 1 — SvelteKit, Kasir, Katalog Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Aplikasi SvelteKit yang cukup untuk berjualan — login, buka/tutup shift, papan menu dengan harga per lot, keranjang, checkout, katalog bahan & produk & resep, dan riwayat transaksi. Tahap ini berakhir di cutover.

**Architecture:** SvelteKit App Router dengan `adapter-vercel`. Autentikasi cookie-based lewat `@supabase/ssr`; setiap request server membawa sesi user sehingga RLS tetap berlaku. Penulisan data lewat form actions yang memanggil RPC dari tahap 0b. Harga dan HPP tidak pernah dihitung di TypeScript — selalu dibaca dari `v_harga_produk`.

**Tech Stack:** SvelteKit 2, Svelte 5 (runes), TypeScript, Tailwind CSS 4, `@supabase/ssr`, `@supabase/supabase-js`, Vitest, `adapter-vercel`.

**Spec:** [`docs/specs/2026-09-08-rombak-pos-sveltekit-design.md`](../specs/2026-09-08-rombak-pos-sveltekit-design.md)

**Prasyarat:** Tahap 0b selesai — `npx supabase@2.117.0 test db` hijau.

## Global Constraints

- **Repo sama**, kode baru di `src/`. File aplikasi lama di root (`index.html`, `js/`, `pages/`, `*.css`) **tidak disentuh** sampai cutover.
- **Dilarang menghitung harga atau HPP di TypeScript.** Satu-satunya sumber adalah view `v_harga_produk` dan RPC `buat_transaksi`.
- **Dilarang memanggil Supabase dari komponen `.svelte`.** Semua akses data lewat `+page.server.ts` / `+layout.server.ts` dan `src/lib/services/*`.
- **Semua penulisan lewat form action**, bukan `fetch` dari client — agar bekerja tanpa JS dan agar sesi selalu tervalidasi di server.
- Sesi diverifikasi dengan `supabase.auth.getUser()`, **bukan** `getSession()` saja — `getSession()` membaca cookie tanpa memverifikasi ke server auth.
- **Semua identifier dan teks UI Bahasa Indonesia.**
- Versi dependency dipastikan saat instalasi (`npm view <paket> version`), tidak ditulis dari ingatan.
- Font Axiforma yang sudah ada di `font/` dipakai ulang, disalin ke `static/font/`.
- Commit setiap akhir task.

---

## Struktur file

```
src/
  app.css                        # direktif Tailwind + @font-face Axiforma
  app.d.ts                       # tipe App.Locals
  hooks.server.ts                # client Supabase per-request + guard rute
  lib/
    server/supabase.ts           # pembuat client server
    services/
      bahan.ts    produk.ts    resep.ts
      kasir.ts    transaksi.ts  shift.ts
    domain/
      keranjang.ts               # murni: tambah/kurang/total. Tanpa I/O.
      format.ts                  # rupiah, tanggal, gram
    types/db.ts                  # hasil generate dari schema
    ui/
      Tombol.svelte  Kartu.svelte  Kolom.svelte  Pesan.svelte
  routes/
    +layout.svelte
    (auth)/masuk/+page.svelte    +page.server.ts
    (app)/
      +layout.svelte  +layout.server.ts
      +page.server.ts            # redirect ke /kasir
      kasir/                     +page.svelte  +page.server.ts
      katalog/
        bahan/                   +page.svelte  +page.server.ts
        produk/                  +page.svelte  +page.server.ts
        produk/[id]/resep/       +page.svelte  +page.server.ts
      riwayat/                   +page.svelte  +page.server.ts
      shift/                     +page.svelte  +page.server.ts
static/font/                     # salinan Axiforma
```

Pembagiannya: `services/` hanya bicara ke Supabase, `domain/` hanya menghitung, `routes/` hanya merangkai. Tidak ada file yang melakukan lebih dari satu di antaranya.

---

### Task 1: Scaffold SvelteKit, Tailwind, dan adapter Vercel

**Files:**
- Create: `svelte.config.js`, `vite.config.ts`, `tsconfig.json`, `src/app.html`, `src/app.css`, `src/app.d.ts`, `src/routes/+layout.svelte`
- Modify: `package.json`, `.gitignore`
- Create: `static/font/` (salinan dari `font/`)

**Interfaces:**
- Consumes: —
- Produces: proyek SvelteKit yang bisa `npm run dev` dan `npm run build`

- [ ] **Step 1: Pasang dependency**

Cek versi terbaru dulu, jangan tulis dari ingatan:

```bash
npm view @sveltejs/kit version
npm view svelte version
npm view tailwindcss version
npm view @supabase/ssr version
```

```bash
npm install -D @sveltejs/kit @sveltejs/adapter-vercel @sveltejs/vite-plugin-svelte \
  svelte svelte-check typescript vite vitest tailwindcss @tailwindcss/vite
npm install @supabase/supabase-js @supabase/ssr
```

- [ ] **Step 2: Tulis konfigurasi**

`svelte.config.js`:

```js
import adapter from '@sveltejs/adapter-vercel';
import { vitePreprocess } from '@sveltejs/vite-plugin-svelte';

export default {
  preprocess: vitePreprocess(),
  kit: { adapter: adapter() }
};
```

`vite.config.ts`:

```ts
import { sveltekit } from '@sveltejs/kit/vite';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig } from 'vite';

export default defineConfig({
  plugins: [tailwindcss(), sveltekit()],
  test: { include: ['src/**/*.test.ts'] }
});
```

`tsconfig.json`:

```json
{
  "extends": "./.svelte-kit/tsconfig.json",
  "compilerOptions": {
    "strict": true,
    "moduleResolution": "bundler",
    "verbatimModuleSyntax": true
  }
}
```

- [ ] **Step 3: Salin font dan tulis `src/app.css`**

```bash
mkdir -p static/font
cp font/Axiforma-Regular.woff2 font/Axiforma-Medium.woff2 \
   font/Axiforma-SemiBold.woff2 font/Axiforma-Bold.woff2 static/font/
```

`src/app.css`:

```css
@import 'tailwindcss';

@font-face {
  font-family: 'Axiforma';
  src: url('/font/Axiforma-Regular.woff2') format('woff2');
  font-weight: 400; font-display: swap;
}
@font-face {
  font-family: 'Axiforma';
  src: url('/font/Axiforma-Medium.woff2') format('woff2');
  font-weight: 500; font-display: swap;
}
@font-face {
  font-family: 'Axiforma';
  src: url('/font/Axiforma-SemiBold.woff2') format('woff2');
  font-weight: 600; font-display: swap;
}
@font-face {
  font-family: 'Axiforma';
  src: url('/font/Axiforma-Bold.woff2') format('woff2');
  font-weight: 700; font-display: swap;
}

@theme {
  --font-sans: 'Axiforma', ui-sans-serif, system-ui, sans-serif;
}
```

`src/app.html`:

```html
<!doctype html>
<html lang="id">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover" />
    <link rel="icon" href="%sveltekit.assets%/favicon.png" />
    %sveltekit.head%
  </head>
  <body data-sveltekit-preload-data="hover">
    <div style="display: contents">%sveltekit.body%</div>
  </body>
</html>
```

`src/routes/+layout.svelte`:

```svelte
<script lang="ts">
  import '../app.css';
  let { children } = $props();
</script>

{@render children()}
```

- [ ] **Step 4: Tambahkan script npm dan gitignore**

Tambahkan ke `package.json` bagian `scripts` (pertahankan script Capacitor yang sudah ada):

```json
{
  "dev": "vite dev",
  "build": "vite build",
  "preview": "vite preview",
  "cek": "svelte-check --tsconfig ./tsconfig.json",
  "test": "vitest run"
}
```

```bash
cat >> .gitignore <<'EOF'

# SvelteKit
.svelte-kit
/build
/.vercel
EOF
```

- [ ] **Step 5: Verifikasi build**

Run: `npm run build`
Expected: build sukses, tanpa error.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(web): scaffold SvelteKit + Tailwind + adapter-vercel"
```

---

### Task 2: Autentikasi Supabase dan guard rute

**Files:**
- Create: `src/hooks.server.ts`, `src/lib/server/supabase.ts`, `src/app.d.ts`
- Create: `.env.example`
- Modify: `.gitignore`

**Interfaces:**
- Consumes: schema tahap 0b
- Produces:
  - `event.locals.supabase: SupabaseClient`
  - `event.locals.sesiAman(): Promise<{ user: User | null; peran: 'owner' | 'kasir' | null }>`

- [ ] **Step 1: Siapkan environment**

`.env.example`:

```
PUBLIC_SUPABASE_URL=http://127.0.0.1:54321
PUBLIC_SUPABASE_ANON_KEY=<anon key dari `npx supabase@2.117.0 status`>
```

```bash
cp .env.example .env.local
echo ".env.local" >> .gitignore
```

Isi `.env.local` dengan nilai dari `npx supabase@2.117.0 status -o env`.

- [ ] **Step 2: Tulis tipe locals**

`src/app.d.ts`:

```ts
import type { SupabaseClient, User } from '@supabase/supabase-js';

declare global {
  namespace App {
    interface Locals {
      supabase: SupabaseClient;
      sesiAman: () => Promise<{ user: User | null; peran: 'owner' | 'kasir' | null }>;
    }
    interface PageData {
      user: { id: string; email: string | null } | null;
      peran: 'owner' | 'kasir' | null;
    }
  }
}

export {};
```

- [ ] **Step 3: Tulis hooks**

`src/hooks.server.ts`:

```ts
import { createServerClient } from '@supabase/ssr';
import { redirect, type Handle } from '@sveltejs/kit';
import { PUBLIC_SUPABASE_URL, PUBLIC_SUPABASE_ANON_KEY } from '$env/static/public';

const RUTE_PUBLIK = ['/masuk'];

export const handle: Handle = async ({ event, resolve }) => {
  event.locals.supabase = createServerClient(PUBLIC_SUPABASE_URL, PUBLIC_SUPABASE_ANON_KEY, {
    cookies: {
      getAll: () => event.cookies.getAll(),
      setAll: (daftar) => {
        for (const { name, value, options } of daftar) {
          event.cookies.set(name, value, { ...options, path: '/' });
        }
      }
    }
  });

  // getUser() memverifikasi token ke server auth. getSession() hanya membaca
  // cookie tanpa verifikasi, jadi tidak boleh dipakai sendirian untuk otorisasi.
  event.locals.sesiAman = async () => {
    const { data, error } = await event.locals.supabase.auth.getUser();
    if (error || !data.user) return { user: null, peran: null };

    const { data: baris } = await event.locals.supabase
      .from('pengguna')
      .select('peran')
      .eq('id', data.user.id)
      .maybeSingle();

    return { user: data.user, peran: baris?.peran ?? null };
  };

  const { user } = await event.locals.sesiAman();
  const publik = RUTE_PUBLIK.some((r) => event.url.pathname.startsWith(r));

  if (!user && !publik) throw redirect(303, '/masuk');
  if (user && publik) throw redirect(303, '/kasir');

  return resolve(event, {
    filterSerializedResponseHeaders: (nama) => nama === 'content-range'
  });
};
```

- [ ] **Step 4: Tulis pembuat client untuk service**

`src/lib/server/supabase.ts`:

```ts
import type { SupabaseClient } from '@supabase/supabase-js';

/** Semua service menerima client dari locals, tidak membuat sendiri,
 *  supaya sesi user selalu ikut dan RLS tetap berlaku. */
export type Db = SupabaseClient;
```

- [ ] **Step 5: Verifikasi**

Run: `npm run cek && npm run build`
Expected: tanpa error.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(web): sesi Supabase cookie-based + guard rute"
```

---

### Task 3: Halaman login

**Files:**
- Create: `src/routes/(auth)/masuk/+page.svelte`, `src/routes/(auth)/masuk/+page.server.ts`
- Create: `src/lib/ui/Pesan.svelte`, `src/lib/ui/Tombol.svelte`, `src/lib/ui/Kolom.svelte`

**Interfaces:**
- Consumes: `event.locals.supabase`
- Produces: rute `/masuk`; komponen `Pesan`, `Tombol`, `Kolom`

- [ ] **Step 1: Tulis komponen UI dasar**

`src/lib/ui/Tombol.svelte`:

```svelte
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
```

`src/lib/ui/Kolom.svelte`:

```svelte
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
```

`src/lib/ui/Pesan.svelte`:

```svelte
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
```

- [ ] **Step 2: Tulis form action**

`src/routes/(auth)/masuk/+page.server.ts`:

```ts
import { fail, redirect } from '@sveltejs/kit';
import type { Actions } from './$types';

export const actions: Actions = {
  default: async ({ request, locals }) => {
    const data = await request.formData();
    const email = String(data.get('email') ?? '');
    const sandi = String(data.get('sandi') ?? '');

    if (!email || !sandi) {
      return fail(400, { pesan: 'Email dan kata sandi wajib diisi', email });
    }

    const { error } = await locals.supabase.auth.signInWithPassword({
      email,
      password: sandi
    });

    if (error) {
      return fail(401, { pesan: 'Email atau kata sandi salah', email });
    }

    throw redirect(303, '/kasir');
  }
};
```

- [ ] **Step 3: Tulis halaman**

`src/routes/(auth)/masuk/+page.svelte`:

```svelte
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
```

- [ ] **Step 4: Uji manual**

```bash
npx supabase@2.117.0 start
npm run dev
```

Buat user uji lewat Studio lokal (`http://127.0.0.1:54323`) → Authentication → Add user,
lalu tambahkan barisnya di tabel `pengguna` dengan `peran = 'owner'`.

Buka `http://localhost:5173/masuk`. Login salah → pesan galat. Login benar → pindah ke `/kasir`.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(web): halaman masuk + komponen UI dasar"
```

---

### Task 4: Layout aplikasi dan navigasi

**Files:**
- Create: `src/routes/(app)/+layout.server.ts`, `src/routes/(app)/+layout.svelte`, `src/routes/(app)/+page.server.ts`
- Create: `src/lib/domain/format.ts`, `src/lib/domain/format.test.ts`

**Interfaces:**
- Consumes: `locals.sesiAman()`
- Produces:
  - `rupiah(n: number): string`
  - `gram(n: number): string`
  - `tanggalSingkat(iso: string): string`
  - `data.user`, `data.peran` untuk seluruh rute `(app)`

- [ ] **Step 1: Tulis test yang gagal**

`src/lib/domain/format.test.ts`:

```ts
import { describe, it, expect } from 'vitest';
import { rupiah, gram, tanggalSingkat } from './format';

describe('rupiah', () => {
  it('memformat dengan pemisah ribuan dan tanpa desimal', () => {
    expect(rupiah(6000)).toBe('Rp 6.000');
    expect(rupiah(1234567)).toBe('Rp 1.234.567');
  });
  it('menangani nol dan negatif', () => {
    expect(rupiah(0)).toBe('Rp 0');
    expect(rupiah(-5000)).toBe('−Rp 5.000');
  });
});

describe('gram', () => {
  it('memakai kg di atas seribu', () => {
    expect(gram(934)).toBe('934 g');
    expect(gram(1000)).toBe('1 kg');
    expect(gram(1250)).toBe('1,25 kg');
  });
  it('menampilkan stok minus apa adanya', () => {
    expect(gram(-72)).toBe('−72 g');
  });
});

describe('tanggalSingkat', () => {
  it('memformat sebagai tanggal Indonesia', () => {
    expect(tanggalSingkat('2026-09-08T03:00:00Z')).toBe('8 Sep 2026');
  });
});
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npm run test`
Expected: FAIL — modul `./format` tidak ditemukan.

- [ ] **Step 3: Tulis implementasi**

`src/lib/domain/format.ts`:

```ts
const NF = new Intl.NumberFormat('id-ID');

export function rupiah(n: number): string {
  const tanda = n < 0 ? '−' : '';
  return `${tanda}Rp ${NF.format(Math.abs(Math.round(n)))}`;
}

export function gram(n: number): string {
  const tanda = n < 0 ? '−' : '';
  const abs = Math.abs(n);
  if (abs >= 1000) {
    return `${tanda}${NF.format(abs / 1000)} kg`;
  }
  return `${tanda}${NF.format(abs)} g`;
}

export function tanggalSingkat(iso: string): string {
  return new Intl.DateTimeFormat('id-ID', {
    day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Asia/Jakarta'
  }).format(new Date(iso));
}
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

Run: `npm run test`
Expected: PASS, 5 test.

- [ ] **Step 5: Tulis layout**

`src/routes/(app)/+layout.server.ts`:

```ts
import type { LayoutServerLoad } from './$types';

export const load: LayoutServerLoad = async ({ locals }) => {
  const { user, peran } = await locals.sesiAman();
  return {
    user: user ? { id: user.id, email: user.email ?? null } : null,
    peran
  };
};
```

`src/routes/(app)/+page.server.ts`:

```ts
import { redirect } from '@sveltejs/kit';

export const load = () => { throw redirect(303, '/kasir'); };
```

`src/routes/(app)/+layout.svelte`:

```svelte
<script lang="ts">
  import { page } from '$app/state';
  let { data, children } = $props();

  const menu = [
    { href: '/kasir',          label: 'Kasir',   owner: false },
    { href: '/katalog/produk', label: 'Katalog', owner: false },
    { href: '/riwayat',        label: 'Riwayat', owner: false },
    { href: '/shift',          label: 'Shift',   owner: false }
  ];

  const terlihat = $derived(menu.filter((m) => !m.owner || data.peran === 'owner'));
</script>

<div class="flex min-h-dvh flex-col bg-stone-50 font-sans">
  <main class="flex-1 pb-20">
    {@render children()}
  </main>

  <nav class="fixed inset-x-0 bottom-0 border-t border-stone-200 bg-white
              pb-[env(safe-area-inset-bottom)]">
    <ul class="mx-auto flex max-w-lg">
      {#each terlihat as m (m.href)}
        <li class="flex-1">
          <a
            href={m.href}
            class="block py-3 text-center text-sm font-medium
                   {page.url.pathname.startsWith(m.href)
                     ? 'text-stone-900'
                     : 'text-stone-400'}"
          >
            {m.label}
          </a>
        </li>
      {/each}
    </ul>
  </nav>
</div>
```

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(web): layout aplikasi, navigasi, helper format"
```

---

### Task 5: Tipe database dan service dasar

**Files:**
- Create: `src/lib/types/db.ts` (hasil generate)
- Create: `src/lib/services/bahan.ts`, `src/lib/services/produk.ts`, `src/lib/services/shift.ts`
- Modify: `package.json`

**Interfaces:**
- Consumes: schema tahap 0b
- Produces:
  - `daftarBahan(db, opsi?): Promise<Bahan[]>`, `daftarLotBean(db): Promise<LotBean[]>`
  - `daftarProduk(db): Promise<Produk[]>`
  - `shiftTerbuka(db): Promise<Shift | null>`, `bukaShift(db, kasAwal)`, `tutupShift(db, id)`

- [ ] **Step 1: Generate tipe**

Tambahkan script ke `package.json`:

```json
{ "tipe:db": "npx supabase@2.117.0 gen types typescript --local > src/lib/types/db.ts" }
```

```bash
mkdir -p src/lib/types
npm run tipe:db
```

- [ ] **Step 2: Tulis service bahan**

`src/lib/services/bahan.ts`:

```ts
import type { Db } from '$lib/server/supabase';

export type Bahan = {
  id: number; nama: string; jenis: 'bean' | 'non_bean' | 'barang';
  satuan: 'gram' | 'ml' | 'pcs'; lacak_stok: boolean; aktif: boolean;
  kelompok: string | null; roaster: string | null; proses: string | null;
};

export type LotBean = Bahan & { stok: number; harga_satuan: number | null };

export async function daftarBahan(db: Db, jenis?: Bahan['jenis']): Promise<Bahan[]> {
  let q = db.from('bahan')
    .select('id, nama, jenis, satuan, lacak_stok, aktif, kelompok, roaster, proses')
    .order('nama');
  if (jenis) q = q.eq('jenis', jenis);

  const { data, error } = await q;
  if (error) throw new Error(`Gagal memuat bahan: ${error.message}`);
  return data as Bahan[];
}

/** Lot bean beserta sisa stok dan harga per gram. */
export async function daftarLotBean(db: Db): Promise<LotBean[]> {
  const [bahan, stok, harga] = await Promise.all([
    daftarBahan(db, 'bean'),
    db.from('v_stok_bahan').select('id, stok'),
    db.from('bahan_harga').select('bahan_id, harga_satuan')
  ]);

  if (stok.error)  throw new Error(`Gagal memuat stok: ${stok.error.message}`);
  if (harga.error) throw new Error(`Gagal memuat harga: ${harga.error.message}`);

  const petaStok  = new Map(stok.data.map((r) => [r.id, Number(r.stok)]));
  const petaHarga = new Map(harga.data.map((r) => [r.bahan_id, Number(r.harga_satuan)]));

  return bahan.map((b) => ({
    ...b,
    stok: petaStok.get(b.id) ?? 0,
    harga_satuan: petaHarga.get(b.id) ?? null
  }));
}

export async function catatPembelianBean(
  db: Db,
  isi: {
    nama: string; roaster: string | null; proses: string | null;
    tglRoast: string | null; gram: number; hargaTotal: number;
    wadahId: number; kelompok: string | null;
  }
): Promise<number> {
  const { data, error } = await db.rpc('catat_pembelian_bean', {
    p_nama: isi.nama, p_roaster: isi.roaster, p_proses: isi.proses,
    p_tgl_roast: isi.tglRoast, p_gram: isi.gram, p_harga_total: isi.hargaTotal,
    p_wadah_id: isi.wadahId, p_kelompok: isi.kelompok
  });
  if (error) throw new Error(`Gagal mencatat pembelian: ${error.message}`);
  return data as number;
}
```

- [ ] **Step 3: Tulis service produk**

`src/lib/services/produk.ts`:

```ts
import type { Db } from '$lib/server/supabase';

export type Produk = {
  id: number; nama: string; kategori: string; aktif: boolean;
  harga_mode: 'turunan' | 'tetap'; harga_tetap: number | null;
  margin: number; pembulatan: number; biaya_lain: number;
};

export async function daftarProduk(db: Db): Promise<Produk[]> {
  const { data, error } = await db.from('produk')
    .select('id, nama, kategori, aktif, harga_mode, harga_tetap, margin, pembulatan, biaya_lain')
    .order('kategori').order('nama');
  if (error) throw new Error(`Gagal memuat produk: ${error.message}`);
  return data as Produk[];
}

export async function simpanProduk(
  db: Db,
  isi: Omit<Produk, 'id'> & { id?: number }
): Promise<number> {
  const { data, error } = await db.from('produk')
    .upsert(isi as never).select('id').single();
  if (error) throw new Error(`Gagal menyimpan produk: ${error.message}`);
  return (data as { id: number }).id;
}
```

- [ ] **Step 4: Tulis service shift**

`src/lib/services/shift.ts`:

```ts
import type { Db } from '$lib/server/supabase';

export type Shift = {
  id: number; dibuka_oleh: string; dibuka_pada: string;
  kas_awal: number; ditutup_pada: string | null;
};

export async function shiftTerbuka(db: Db): Promise<Shift | null> {
  const { data, error } = await db.from('shift')
    .select('id, dibuka_oleh, dibuka_pada, kas_awal, ditutup_pada')
    .is('ditutup_pada', null).maybeSingle();
  if (error) throw new Error(`Gagal memuat shift: ${error.message}`);
  return data as Shift | null;
}

export async function bukaShift(db: Db, userId: string, kasAwal: number): Promise<void> {
  const { error } = await db.from('shift')
    .insert({ dibuka_oleh: userId, kas_awal: kasAwal });
  if (error) throw new Error(`Gagal membuka shift: ${error.message}`);
}

export async function tutupShift(db: Db, id: number, userId: string): Promise<void> {
  const { error } = await db.from('shift')
    .update({ ditutup_pada: new Date().toISOString(), ditutup_oleh: userId })
    .eq('id', id);
  if (error) throw new Error(`Gagal menutup shift: ${error.message}`);
}
```

- [ ] **Step 5: Verifikasi**

Run: `npm run cek`
Expected: tanpa error tipe.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "feat(web): tipe database + service bahan, produk, shift"
```

---

### Task 6: Halaman shift

**Files:**
- Create: `src/routes/(app)/shift/+page.svelte`, `src/routes/(app)/shift/+page.server.ts`

**Interfaces:**
- Consumes: `shiftTerbuka`, `bukaShift`, `tutupShift` (Task 5)
- Produces: rute `/shift`

Shift harus terbuka sebelum kasir bisa menyimpan transaksi (RPC `buat_transaksi` menolak jika tidak ada), jadi halaman ini mendahului kasir.

- [ ] **Step 1: Tulis loader dan action**

`src/routes/(app)/shift/+page.server.ts`:

```ts
import { fail } from '@sveltejs/kit';
import { shiftTerbuka, bukaShift, tutupShift } from '$lib/services/shift';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => ({
  shift: await shiftTerbuka(locals.supabase)
});

export const actions: Actions = {
  buka: async ({ request, locals }) => {
    const { user } = await locals.sesiAman();
    if (!user) return fail(401, { pesan: 'Sesi berakhir' });

    const data = await request.formData();
    const kasAwal = Number(data.get('kas_awal') ?? 0);
    if (!Number.isFinite(kasAwal) || kasAwal < 0) {
      return fail(400, { pesan: 'Kas awal tidak valid' });
    }

    try {
      await bukaShift(locals.supabase, user.id, kasAwal);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { pesan: 'Shift dibuka' };
  },

  tutup: async ({ request, locals }) => {
    const { user } = await locals.sesiAman();
    if (!user) return fail(401, { pesan: 'Sesi berakhir' });

    const id = Number((await request.formData()).get('id'));
    try {
      await tutupShift(locals.supabase, id, user.id);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { pesan: 'Shift ditutup' };
  }
};
```

- [ ] **Step 2: Tulis halaman**

`src/routes/(app)/shift/+page.svelte`:

```svelte
<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah, tanggalSingkat } from '$lib/domain/format';

  let { data, form } = $props();
</script>

<svelte:head><title>Shift — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <h1 class="text-xl font-bold text-stone-900">Shift</h1>

  {#if form?.pesan}<Pesan jenis={form.pesan.includes('Gagal') ? 'galat' : 'sukses'}>
    {form.pesan}
  </Pesan>{/if}

  {#if data.shift}
    <div class="rounded-xl bg-white p-4 shadow-sm">
      <p class="text-sm text-stone-500">Dibuka {tanggalSingkat(data.shift.dibuka_pada)}</p>
      <p class="mt-1 text-lg font-semibold">Kas awal {rupiah(data.shift.kas_awal)}</p>
    </div>

    <form method="POST" action="?/tutup" use:enhance>
      <input type="hidden" name="id" value={data.shift.id} />
      <Tombol type="submit" jenis="bahaya">Tutup shift</Tombol>
    </form>
  {:else}
    <form method="POST" action="?/buka" class="flex flex-col gap-4" use:enhance>
      <Kolom label="Kas awal di laci" name="kas_awal" type="number" required value="0" />
      <Tombol type="submit">Buka shift</Tombol>
    </form>
  {/if}
</section>
```

- [ ] **Step 3: Uji manual**

`npm run dev` → buka `/shift`. Buka shift, muat ulang, pastikan tampil. Coba buka shift kedua lewat tab lain → ditolak dengan pesan (constraint `satu_shift_terbuka`).

- [ ] **Step 4: Commit**

```bash
git add -A
git commit -m "feat(web): halaman buka/tutup shift"
```

---

### Task 7: Keranjang (logika murni)

**Files:**
- Create: `src/lib/domain/keranjang.ts`, `src/lib/domain/keranjang.test.ts`

**Interfaces:**
- Consumes: —
- Produces:
  - `type BarisKeranjang = { produkId: number; bahanBeanId: number | null; nama: string; beanNama: string | null; harga: number; qty: number }`
  - `tambah(isi, baris): BarisKeranjang[]`
  - `ubahQty(isi, kunci, qty): BarisKeranjang[]`
  - `kunciBaris(b): string`
  - `totalKeranjang(isi): number`

- [ ] **Step 1: Tulis test yang gagal**

`src/lib/domain/keranjang.test.ts`:

```ts
import { describe, it, expect } from 'vitest';
import { tambah, ubahQty, totalKeranjang, kunciBaris, type BarisKeranjang } from './keranjang';

const v60Gayo: Omit<BarisKeranjang, 'qty'> = {
  produkId: 1, bahanBeanId: 10, nama: 'V60', beanNama: 'Gayo', harga: 6000
};
const v60Kenya: Omit<BarisKeranjang, 'qty'> = {
  produkId: 1, bahanBeanId: 11, nama: 'V60', beanNama: 'Kenya', harga: 7000
};

describe('keranjang', () => {
  it('menambahkan baris baru', () => {
    const isi = tambah([], v60Gayo);
    expect(isi).toHaveLength(1);
    expect(isi[0].qty).toBe(1);
  });

  it('menaikkan qty kalau produk dan bean sama', () => {
    const isi = tambah(tambah([], v60Gayo), v60Gayo);
    expect(isi).toHaveLength(1);
    expect(isi[0].qty).toBe(2);
  });

  it('memisahkan baris kalau beannya beda meski produknya sama', () => {
    const isi = tambah(tambah([], v60Gayo), v60Kenya);
    expect(isi).toHaveLength(2);
  });

  it('menghapus baris kalau qty jadi nol', () => {
    const isi = tambah([], v60Gayo);
    expect(ubahQty(isi, kunciBaris(isi[0]), 0)).toHaveLength(0);
  });

  it('menjumlahkan total dari harga × qty', () => {
    let isi = tambah([], v60Gayo);
    isi = ubahQty(isi, kunciBaris(isi[0]), 3);
    isi = tambah(isi, v60Kenya);
    expect(totalKeranjang(isi)).toBe(3 * 6000 + 7000);
  });
});
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npm run test`
Expected: FAIL — modul `./keranjang` tidak ditemukan.

- [ ] **Step 3: Tulis implementasi**

`src/lib/domain/keranjang.ts`:

```ts
export type BarisKeranjang = {
  produkId: number;
  bahanBeanId: number | null;
  nama: string;
  beanNama: string | null;
  harga: number;
  qty: number;
};

/** Produk yang sama dengan bean berbeda adalah baris berbeda:
 *  harganya memang berbeda karena HPP-nya ikut lot. */
export function kunciBaris(b: Pick<BarisKeranjang, 'produkId' | 'bahanBeanId'>): string {
  return `${b.produkId}:${b.bahanBeanId ?? '-'}`;
}

export function tambah(
  isi: BarisKeranjang[],
  baris: Omit<BarisKeranjang, 'qty'>
): BarisKeranjang[] {
  const kunci = kunciBaris(baris);
  const ada = isi.find((b) => kunciBaris(b) === kunci);
  if (ada) {
    return isi.map((b) => (kunciBaris(b) === kunci ? { ...b, qty: b.qty + 1 } : b));
  }
  return [...isi, { ...baris, qty: 1 }];
}

export function ubahQty(
  isi: BarisKeranjang[],
  kunci: string,
  qty: number
): BarisKeranjang[] {
  if (qty <= 0) return isi.filter((b) => kunciBaris(b) !== kunci);
  return isi.map((b) => (kunciBaris(b) === kunci ? { ...b, qty } : b));
}

export function totalKeranjang(isi: BarisKeranjang[]): number {
  return isi.reduce((jml, b) => jml + b.harga * b.qty, 0);
}
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

Run: `npm run test`
Expected: PASS, 5 test keranjang + 5 test format.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(web): logika keranjang murni + test"
```

---

### Task 8: Halaman kasir

**Files:**
- Create: `src/lib/services/kasir.ts`, `src/lib/services/transaksi.ts`
- Create: `src/routes/(app)/kasir/+page.svelte`, `src/routes/(app)/kasir/+page.server.ts`

**Interfaces:**
- Consumes: `v_harga_produk`, RPC `buat_transaksi`, keranjang (Task 7)
- Produces:
  - `papanMenu(db): Promise<BarisMenu[]>` dengan `BarisMenu = { produk_id, produk_nama, bahan_bean_id, bean_nama, hpp, harga_jual }`
  - `daftarWadah(db): Promise<Wadah[]>`
  - `buatTransaksi(db, items, wadahId, clientRequestId): Promise<{ id: number; nomor: string }>`

- [ ] **Step 1: Tulis service**

`src/lib/services/kasir.ts`:

```ts
import type { Db } from '$lib/server/supabase';

export type BarisMenu = {
  produk_id: number; produk_nama: string;
  bahan_bean_id: number | null; bean_nama: string | null;
  hpp: number; harga_jual: number;
};

export type Wadah = { id: number; nama: string; jenis: 'tunai' | 'bank' | 'ewallet' };

/** Harga TIDAK PERNAH dihitung di TypeScript. Selalu dari view ini. */
export async function papanMenu(db: Db): Promise<BarisMenu[]> {
  const { data, error } = await db.from('v_harga_produk')
    .select('produk_id, produk_nama, bahan_bean_id, bean_nama, hpp, harga_jual')
    .order('produk_nama');
  if (error) throw new Error(`Gagal memuat menu: ${error.message}`);
  return (data as BarisMenu[]).map((b) => ({
    ...b, hpp: Number(b.hpp), harga_jual: Number(b.harga_jual)
  }));
}

export async function daftarWadah(db: Db): Promise<Wadah[]> {
  const { data, error } = await db.from('kas_wadah')
    .select('id, nama, jenis').eq('aktif', true).order('id');
  if (error) throw new Error(`Gagal memuat wadah kas: ${error.message}`);
  return data as Wadah[];
}
```

`src/lib/services/transaksi.ts`:

```ts
import type { Db } from '$lib/server/supabase';

export type ItemTransaksi = {
  produk_id: number; bahan_bean_id: number | null; qty: number;
};

export async function buatTransaksi(
  db: Db,
  items: ItemTransaksi[],
  wadahId: number,
  clientRequestId: string
): Promise<{ id: number; nomor: string }> {
  const { data, error } = await db.rpc('buat_transaksi', {
    p_items: items,
    p_wadah_id: wadahId,
    p_client_request_id: clientRequestId,
    p_catatan: null
  });
  if (error) throw new Error(`Gagal menyimpan transaksi: ${error.message}`);
  return data as { id: number; nomor: string };
}

export type RingkasTransaksi = {
  id: number; nomor: string; total: number; terjadi_pada: string;
  dibatalkan_pada: string | null; kas_wadah: { nama: string } | null;
};

export async function riwayatTransaksi(db: Db, batas = 50): Promise<RingkasTransaksi[]> {
  const { data, error } = await db.from('transaksi')
    .select('id, nomor, total, terjadi_pada, dibatalkan_pada, kas_wadah(nama)')
    .order('terjadi_pada', { ascending: false })
    .limit(batas);
  if (error) throw new Error(`Gagal memuat riwayat: ${error.message}`);
  return data as unknown as RingkasTransaksi[];
}
```

- [ ] **Step 2: Tulis loader dan action**

`src/routes/(app)/kasir/+page.server.ts`:

```ts
import { fail } from '@sveltejs/kit';
import { papanMenu, daftarWadah } from '$lib/services/kasir';
import { buatTransaksi, type ItemTransaksi } from '$lib/services/transaksi';
import { shiftTerbuka } from '$lib/services/shift';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const [menu, wadah, shift] = await Promise.all([
    papanMenu(locals.supabase),
    daftarWadah(locals.supabase),
    shiftTerbuka(locals.supabase)
  ]);
  return { menu, wadah, adaShift: shift !== null };
};

export const actions: Actions = {
  simpan: async ({ request, locals }) => {
    const data = await request.formData();
    const wadahId = Number(data.get('wadah_id'));
    const kunciIdem = String(data.get('kunci_idempotensi') ?? '');

    let items: ItemTransaksi[];
    try {
      items = JSON.parse(String(data.get('items') ?? '[]'));
    } catch {
      return fail(400, { pesan: 'Isi keranjang tidak terbaca' });
    }

    if (items.length === 0) return fail(400, { pesan: 'Keranjang masih kosong' });
    if (!wadahId)          return fail(400, { pesan: 'Pilih metode pembayaran' });
    if (!kunciIdem)        return fail(400, { pesan: 'Kunci idempotensi hilang' });

    try {
      const trx = await buatTransaksi(locals.supabase, items, wadahId, kunciIdem);
      return { pesan: `Tersimpan — ${trx.nomor}`, berhasil: true };
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
  }
};
```

- [ ] **Step 3: Tulis halaman**

`src/routes/(app)/kasir/+page.svelte`:

```svelte
<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah } from '$lib/domain/format';
  import {
    tambah, ubahQty, totalKeranjang, kunciBaris, type BarisKeranjang
  } from '$lib/domain/keranjang';

  let { data, form } = $props();

  let isi = $state<BarisKeranjang[]>([]);
  let wadahId = $state(data.wadah[0]?.id ?? 0);
  let kunciIdem = $state(crypto.randomUUID());

  const total = $derived(totalKeranjang(isi));

  function pilih(m: (typeof data.menu)[number]) {
    isi = tambah(isi, {
      produkId: m.produk_id,
      bahanBeanId: m.bahan_bean_id,
      nama: m.produk_nama,
      beanNama: m.bean_nama,
      harga: m.harga_jual
    });
  }

  const muatan = $derived(JSON.stringify(
    isi.map((b) => ({ produk_id: b.produkId, bahan_bean_id: b.bahanBeanId, qty: b.qty }))
  ));

  $effect(() => {
    if (form?.berhasil) {
      isi = [];
      kunciIdem = crypto.randomUUID();
    }
  });
</script>

<svelte:head><title>Kasir — Toko Terang</title></svelte:head>

<section class="mx-auto max-w-lg p-4">
  <h1 class="mb-3 text-xl font-bold text-stone-900">Kasir</h1>

  {#if !data.adaShift}
    <Pesan>Belum ada shift terbuka. Buka shift dulu di menu Shift.</Pesan>
  {/if}

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  <ul class="mt-3 grid grid-cols-2 gap-2">
    {#each data.menu as m (`${m.produk_id}-${m.bahan_bean_id ?? 0}`)}
      <li>
        <button
          type="button"
          onclick={() => pilih(m)}
          class="w-full rounded-xl bg-white p-3 text-left shadow-sm
                 transition active:scale-[0.98]"
        >
          <span class="block font-semibold text-stone-900">{m.produk_nama}</span>
          {#if m.bean_nama}
            <span class="block text-xs text-stone-500">{m.bean_nama}</span>
          {/if}
          <span class="mt-1 block font-medium text-stone-900">{rupiah(m.harga_jual)}</span>
        </button>
      </li>
    {/each}
  </ul>

  {#if isi.length > 0}
    <div class="mt-4 rounded-xl bg-white p-3 shadow-sm">
      <ul class="divide-y divide-stone-100">
        {#each isi as b (kunciBaris(b))}
          <li class="flex items-center gap-3 py-2">
            <div class="flex-1">
              <p class="font-medium text-stone-900">{b.nama}</p>
              {#if b.beanNama}
                <p class="text-xs text-stone-500">{b.beanNama}</p>
              {/if}
              <p class="text-sm text-stone-600">{rupiah(b.harga)}</p>
            </div>
            <div class="flex items-center gap-2">
              <button
                type="button" aria-label="Kurangi"
                class="size-8 rounded-lg bg-stone-100 font-bold"
                onclick={() => (isi = ubahQty(isi, kunciBaris(b), b.qty - 1))}
              >−</button>
              <span class="w-6 text-center font-medium">{b.qty}</span>
              <button
                type="button" aria-label="Tambah"
                class="size-8 rounded-lg bg-stone-100 font-bold"
                onclick={() => (isi = ubahQty(isi, kunciBaris(b), b.qty + 1))}
              >+</button>
            </div>
          </li>
        {/each}
      </ul>

      <form method="POST" action="?/simpan" class="mt-3 flex flex-col gap-3" use:enhance>
        <input type="hidden" name="items" value={muatan} />
        <input type="hidden" name="kunci_idempotensi" value={kunciIdem} />

        <label class="block">
          <span class="mb-1 block text-sm font-medium text-stone-600">Bayar lewat</span>
          <select
            name="wadah_id" bind:value={wadahId}
            class="w-full rounded-lg border border-stone-300 px-3 py-2.5"
          >
            {#each data.wadah as w (w.id)}
              <option value={w.id}>{w.nama}</option>
            {/each}
          </select>
        </label>

        <div class="flex items-center justify-between text-lg font-bold">
          <span>Total</span><span>{rupiah(total)}</span>
        </div>

        <Tombol type="submit" disabled={!data.adaShift}>Simpan transaksi</Tombol>
      </form>
    </div>
  {/if}
</section>
```

- [ ] **Step 4: Uji manual**

Isi data uji lewat Studio: satu wadah kas `Laci`, satu lot bean dengan stok, satu produk dengan resep. Buka shift, lalu di `/kasir`: pilih menu, ubah qty, simpan.

Verifikasi di Studio: `stok_gerakan` bertambah **tepat satu baris** jenis `jual` per bahan, dan `kas_gerakan` bertambah satu baris `penjualan`.

Tekan tombol simpan dua kali cepat → hanya satu transaksi tercipta (idempotensi).

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(web): halaman kasir dengan papan menu per lot + checkout"
```

---

### Task 9: Katalog bahan

**Files:**
- Create: `src/routes/(app)/katalog/bahan/+page.svelte`, `src/routes/(app)/katalog/bahan/+page.server.ts`

**Interfaces:**
- Consumes: `daftarLotBean`, `daftarBahan`, `catatPembelianBean` (Task 5); `daftarWadah` (Task 8)
- Produces: rute `/katalog/bahan`

- [ ] **Step 1: Tulis loader dan action**

`src/routes/(app)/katalog/bahan/+page.server.ts`:

```ts
import { fail } from '@sveltejs/kit';
import { daftarLotBean, daftarBahan, catatPembelianBean } from '$lib/services/bahan';
import { daftarWadah } from '$lib/services/kasir';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const [lot, nonBean, wadah] = await Promise.all([
    daftarLotBean(locals.supabase),
    daftarBahan(locals.supabase, 'non_bean'),
    daftarWadah(locals.supabase)
  ]);
  return { lot, nonBean, wadah };
};

export const actions: Actions = {
  beliBean: async ({ request, locals }) => {
    const d = await request.formData();
    const gram = Number(d.get('gram'));
    const hargaTotal = Number(d.get('harga_total'));
    const nama = String(d.get('nama') ?? '').trim();

    if (!nama)                            return fail(400, { pesan: 'Nama lot wajib diisi' });
    if (!Number.isFinite(gram) || gram <= 0)
      return fail(400, { pesan: 'Gram harus lebih dari nol' });
    if (!Number.isFinite(hargaTotal) || hargaTotal < 0)
      return fail(400, { pesan: 'Harga tidak valid' });

    try {
      await catatPembelianBean(locals.supabase, {
        nama,
        roaster:  String(d.get('roaster') ?? '') || null,
        proses:   String(d.get('proses') ?? '') || null,
        tglRoast: String(d.get('tgl_roast') ?? '') || null,
        kelompok: String(d.get('kelompok') ?? '') || null,
        gram,
        hargaTotal,
        wadahId: Number(d.get('wadah_id'))
      });
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { pesan: 'Lot tercatat — stok dan kas sudah diperbarui', berhasil: true };
  }
};
```

- [ ] **Step 2: Tulis halaman**

`src/routes/(app)/katalog/bahan/+page.svelte`:

```svelte
<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah, gram } from '$lib/domain/format';

  let { data, form } = $props();
  let bukaForm = $state(false);
</script>

<svelte:head><title>Bahan — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div class="flex items-center justify-between">
    <h1 class="text-xl font-bold text-stone-900">Bahan</h1>
    <Tombol jenis="kedua" onclick={() => (bukaForm = !bukaForm)}>
      {bukaForm ? 'Tutup' : 'Beli lot bean'}
    </Tombol>
  </div>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  {#if bukaForm}
    <form method="POST" action="?/beliBean" class="flex flex-col gap-3 rounded-xl bg-white p-4
                                                   shadow-sm" use:enhance>
      <Kolom label="Nama lot" name="nama" required placeholder="Gayo Wine Natural — Lot Juli" />
      <Kolom label="Kelompok (opsional)" name="kelompok" placeholder="Gayo Wine Natural" />
      <Kolom label="Roaster" name="roaster" />
      <Kolom label="Proses" name="proses" placeholder="natural / washed / honey" />
      <Kolom label="Tanggal roast" name="tgl_roast" type="date" />
      <Kolom label="Berat (gram)" name="gram" type="number" required placeholder="1000" />
      <Kolom label="Harga total (Rp)" name="harga_total" type="number" required
             placeholder="145000" />

      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Dibayar dari</span>
        <select name="wadah_id" class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
          {#each data.wadah as w (w.id)}<option value={w.id}>{w.nama}</option>{/each}
        </select>
      </label>

      <p class="text-xs text-stone-500">
        Harga per gram dihitung sistem. Pembelian ini sekaligus menambah stok
        dan mengurangi kas.
      </p>

      <Tombol type="submit">Simpan pembelian</Tombol>
    </form>
  {/if}

  <h2 class="mt-2 font-semibold text-stone-700">Lot bean</h2>
  <ul class="flex flex-col gap-2">
    {#each data.lot as l (l.id)}
      <li class="rounded-xl bg-white p-3 shadow-sm">
        <div class="flex items-baseline justify-between">
          <span class="font-medium text-stone-900">{l.nama}</span>
          <span class="{l.stok < 0 ? 'text-red-600' : 'text-stone-600'} text-sm">
            {gram(l.stok)}
          </span>
        </div>
        <p class="text-xs text-stone-500">
          {l.roaster ?? '—'} · {l.proses ?? '—'} ·
          {l.harga_satuan ? `${rupiah(l.harga_satuan * 1000)}/kg` : 'harga belum diisi'}
        </p>
      </li>
    {/each}
  </ul>

  <h2 class="mt-2 font-semibold text-stone-700">Bahan non-bean</h2>
  <ul class="flex flex-col gap-2">
    {#each data.nonBean as b (b.id)}
      <li class="rounded-xl bg-white p-3 text-sm shadow-sm">
        <span class="font-medium text-stone-900">{b.nama}</span>
        <span class="text-stone-500"> · per {b.satuan}</span>
      </li>
    {/each}
  </ul>
</section>
```

- [ ] **Step 3: Uji manual**

Catat satu pembelian lot. Verifikasi di Studio: satu baris `bahan`, satu baris `bahan_harga` dengan `harga_satuan = harga_total / gram`, satu `stok_gerakan` jenis `beli`, satu `kas_gerakan` berkategori `belanja_bahan`.

- [ ] **Step 4: Commit**

```bash
git add -A
git commit -m "feat(web): katalog bahan + form pembelian lot bean"
```

---

### Task 10: Katalog produk dan editor resep

**Files:**
- Create: `src/lib/services/resep.ts`
- Create: `src/routes/(app)/katalog/produk/+page.svelte`, `.../+page.server.ts`
- Create: `src/routes/(app)/katalog/produk/[id]/resep/+page.svelte`, `.../+page.server.ts`

**Interfaces:**
- Consumes: `daftarProduk`, `simpanProduk` (Task 5); `daftarBahan` (Task 5)
- Produces:
  - `resepAktif(db, produkId): Promise<{ versi: number; baris: BarisResep[] } | null>`
  - `simpanVersiResep(db, produkId, baris, catatan): Promise<number>`

- [ ] **Step 1: Tulis service resep**

`src/lib/services/resep.ts`:

```ts
import type { Db } from '$lib/server/supabase';

export type BarisResep = {
  peran: 'bean' | 'tetap';
  bahan_id: number | null;
  bahan_nama?: string;
  jumlah: number;
};

export async function resepAktif(
  db: Db, produkId: number
): Promise<{ id: number; versi: number; baris: BarisResep[] } | null> {
  const { data: versi, error: e1 } = await db.from('resep_versi')
    .select('id, versi, berlaku_dari')
    .eq('produk_id', produkId)
    .lte('berlaku_dari', new Date().toISOString().slice(0, 10))
    .order('berlaku_dari', { ascending: false })
    .limit(1).maybeSingle();
  if (e1) throw new Error(`Gagal memuat resep: ${e1.message}`);
  if (!versi) return null;

  const { data: baris, error: e2 } = await db.from('resep_baris')
    .select('peran, bahan_id, jumlah, bahan(nama)')
    .eq('resep_versi_id', versi.id);
  if (e2) throw new Error(`Gagal memuat baris resep: ${e2.message}`);

  return {
    id: versi.id,
    versi: versi.versi,
    baris: (baris as unknown as Array<BarisResep & { bahan: { nama: string } | null }>)
      .map((b) => ({
        peran: b.peran, bahan_id: b.bahan_id,
        bahan_nama: b.bahan?.nama, jumlah: Number(b.jumlah)
      }))
  };
}

/** Mengubah resep berarti membuat VERSI BARU, bukan mengedit yang lama. */
export async function simpanVersiResep(
  db: Db, produkId: number, baris: BarisResep[], catatan: string | null
): Promise<number> {
  const { data: terakhir } = await db.from('resep_versi')
    .select('versi').eq('produk_id', produkId)
    .order('versi', { ascending: false }).limit(1).maybeSingle();

  const versiBaru = (terakhir?.versi ?? 0) + 1;

  const { data: versi, error: e1 } = await db.from('resep_versi')
    .insert({
      produk_id: produkId, versi: versiBaru,
      berlaku_dari: new Date().toISOString().slice(0, 10), catatan
    })
    .select('id').single();
  if (e1) throw new Error(`Gagal membuat versi resep: ${e1.message}`);

  const { error: e2 } = await db.from('resep_baris').insert(
    baris.map((b) => ({
      resep_versi_id: versi.id, peran: b.peran,
      bahan_id: b.peran === 'bean' ? null : b.bahan_id, jumlah: b.jumlah
    }))
  );
  if (e2) throw new Error(`Gagal menyimpan baris resep: ${e2.message}`);

  return versi.id;
}
```

- [ ] **Step 2: Tulis halaman daftar produk**

`src/routes/(app)/katalog/produk/+page.server.ts`:

```ts
import { fail } from '@sveltejs/kit';
import { daftarProduk, simpanProduk } from '$lib/services/produk';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => ({
  produk: await daftarProduk(locals.supabase)
});

export const actions: Actions = {
  simpan: async ({ request, locals }) => {
    const d = await request.formData();
    const mode = String(d.get('harga_mode')) as 'turunan' | 'tetap';
    const hargaTetap = d.get('harga_tetap') ? Number(d.get('harga_tetap')) : null;

    if (mode === 'tetap' && (hargaTetap === null || hargaTetap < 0)) {
      return fail(400, { pesan: 'Harga tetap wajib diisi untuk mode tetap' });
    }

    try {
      await simpanProduk(locals.supabase, {
        nama: String(d.get('nama') ?? '').trim(),
        kategori: String(d.get('kategori') ?? '').trim(),
        aktif: true,
        harga_mode: mode,
        harga_tetap: hargaTetap,
        margin: Number(d.get('margin') ?? 0.3),
        pembulatan: Number(d.get('pembulatan') ?? 1000),
        biaya_lain: Number(d.get('biaya_lain') ?? 0)
      });
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { pesan: 'Produk tersimpan', berhasil: true };
  }
};
```

`src/routes/(app)/katalog/produk/+page.svelte`:

```svelte
<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import { rupiah } from '$lib/domain/format';

  let { data, form } = $props();
  let bukaForm = $state(false);
  let mode = $state<'turunan' | 'tetap'>('turunan');
</script>

<svelte:head><title>Produk — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div class="flex items-center justify-between">
    <h1 class="text-xl font-bold text-stone-900">Produk</h1>
    <div class="flex gap-2">
      <a href="/katalog/bahan" class="rounded-lg bg-stone-100 px-3 py-2 text-sm font-medium">
        Bahan
      </a>
      <Tombol jenis="kedua" onclick={() => (bukaForm = !bukaForm)}>
        {bukaForm ? 'Tutup' : 'Tambah'}
      </Tombol>
    </div>
  </div>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  {#if bukaForm}
    <form method="POST" action="?/simpan" class="flex flex-col gap-3 rounded-xl bg-white p-4
                                                 shadow-sm" use:enhance>
      <Kolom label="Nama" name="nama" required />
      <Kolom label="Kategori" name="kategori" required placeholder="manual brew" />

      <label class="block">
        <span class="mb-1 block text-sm font-medium text-stone-600">Penentuan harga</span>
        <select name="harga_mode" bind:value={mode}
                class="w-full rounded-lg border border-stone-300 px-3 py-2.5">
          <option value="turunan">Turunan dari HPP (kopi)</option>
          <option value="tetap">Harga tetap (buku)</option>
        </select>
      </label>

      {#if mode === 'tetap'}
        <Kolom label="Harga tetap (Rp)" name="harga_tetap" type="number" required />
      {:else}
        <Kolom label="Margin" name="margin" type="number" step="0.01" value="0.3" />
        <Kolom label="Pembulatan (Rp)" name="pembulatan" type="number" value="1000" />
        <Kolom label="Biaya lain per porsi (Rp)" name="biaya_lain" type="number" value="0" />
      {/if}

      <Tombol type="submit">Simpan produk</Tombol>
    </form>
  {/if}

  <ul class="flex flex-col gap-2">
    {#each data.produk as p (p.id)}
      <li class="flex items-center justify-between rounded-xl bg-white p-3 shadow-sm">
        <div>
          <p class="font-medium text-stone-900">{p.nama}</p>
          <p class="text-xs text-stone-500">
            {p.kategori} ·
            {p.harga_mode === 'tetap' ? rupiah(p.harga_tetap ?? 0) : `margin ${p.margin * 100}%`}
          </p>
        </div>
        <a href="/katalog/produk/{p.id}/resep"
           class="rounded-lg bg-stone-100 px-3 py-1.5 text-sm font-medium">Resep</a>
      </li>
    {/each}
  </ul>
</section>
```

- [ ] **Step 3: Tulis editor resep**

`src/routes/(app)/katalog/produk/[id]/resep/+page.server.ts`:

```ts
import { fail, error } from '@sveltejs/kit';
import { resepAktif, simpanVersiResep, type BarisResep } from '$lib/services/resep';
import { daftarBahan } from '$lib/services/bahan';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ params, locals }) => {
  const produkId = Number(params.id);
  if (!Number.isFinite(produkId)) throw error(404, 'Produk tidak ditemukan');

  const { data: produk } = await locals.supabase
    .from('produk').select('id, nama').eq('id', produkId).maybeSingle();
  if (!produk) throw error(404, 'Produk tidak ditemukan');

  const [resep, bahan] = await Promise.all([
    resepAktif(locals.supabase, produkId),
    daftarBahan(locals.supabase)
  ]);

  return { produk, resep, bahan: bahan.filter((b) => b.jenis !== 'bean') };
};

export const actions: Actions = {
  default: async ({ params, request, locals }) => {
    const d = await request.formData();
    const produkId = Number(params.id);

    let baris: BarisResep[];
    try {
      baris = JSON.parse(String(d.get('baris') ?? '[]'));
    } catch {
      return fail(400, { pesan: 'Isi resep tidak terbaca' });
    }

    if (baris.length === 0) return fail(400, { pesan: 'Resep tidak boleh kosong' });
    if (baris.filter((b) => b.peran === 'bean').length > 1) {
      return fail(400, { pesan: 'Hanya boleh ada satu slot bean' });
    }
    if (baris.some((b) => b.jumlah <= 0)) {
      return fail(400, { pesan: 'Jumlah tiap baris harus lebih dari nol' });
    }

    try {
      await simpanVersiResep(
        locals.supabase, produkId, baris,
        String(d.get('catatan') ?? '') || null
      );
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { pesan: 'Versi resep baru tersimpan', berhasil: true };
  }
};
```

`src/routes/(app)/katalog/produk/[id]/resep/+page.svelte`:

```svelte
<script lang="ts">
  import { enhance } from '$app/forms';
  import Tombol from '$lib/ui/Tombol.svelte';
  import Kolom from '$lib/ui/Kolom.svelte';
  import Pesan from '$lib/ui/Pesan.svelte';
  import type { BarisResep } from '$lib/services/resep';

  let { data, form } = $props();
  let baris = $state<BarisResep[]>(data.resep?.baris ?? []);

  const muatan = $derived(JSON.stringify(
    baris.map((b) => ({
      peran: b.peran,
      bahan_id: b.peran === 'bean' ? null : b.bahan_id,
      jumlah: Number(b.jumlah)
    }))
  ));

  const adaSlotBean = $derived(baris.some((b) => b.peran === 'bean'));
</script>

<svelte:head><title>Resep {data.produk.nama} — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div>
    <a href="/katalog/produk" class="text-sm text-stone-500">← Produk</a>
    <h1 class="text-xl font-bold text-stone-900">Resep {data.produk.nama}</h1>
    <p class="text-sm text-stone-500">
      {data.resep ? `Versi aktif: ${data.resep.versi}` : 'Belum punya resep'}
    </p>
  </div>

  {#if form?.pesan}
    <Pesan jenis={form.berhasil ? 'sukses' : 'galat'}>{form.pesan}</Pesan>
  {/if}

  <ul class="flex flex-col gap-2">
    {#each baris as b, i (i)}
      <li class="flex items-center gap-2 rounded-xl bg-white p-3 shadow-sm">
        {#if b.peran === 'bean'}
          <span class="flex-1 font-medium text-stone-900">Slot bean (dipilih saat jual)</span>
        {:else}
          <select
            bind:value={b.bahan_id}
            class="flex-1 rounded-lg border border-stone-300 px-2 py-1.5 text-sm"
          >
            {#each data.bahan as bh (bh.id)}
              <option value={bh.id}>{bh.nama} ({bh.satuan})</option>
            {/each}
          </select>
        {/if}
        <input
          type="number" step="0.001" bind:value={b.jumlah}
          class="w-24 rounded-lg border border-stone-300 px-2 py-1.5 text-sm"
        />
        <button
          type="button" aria-label="Hapus baris"
          class="rounded-lg bg-red-50 px-2 py-1.5 text-sm text-red-600"
          onclick={() => (baris = baris.filter((_, j) => j !== i))}
        >Hapus</button>
      </li>
    {/each}
  </ul>

  <div class="flex gap-2">
    <Tombol
      jenis="kedua"
      disabled={adaSlotBean}
      onclick={() => (baris = [...baris, { peran: 'bean', bahan_id: null, jumlah: 15 }])}
    >+ Slot bean</Tombol>
    <Tombol
      jenis="kedua"
      onclick={() => (baris = [...baris,
        { peran: 'tetap', bahan_id: data.bahan[0]?.id ?? null, jumlah: 1 }])}
    >+ Bahan</Tombol>
  </div>

  <form method="POST" class="flex flex-col gap-3" use:enhance>
    <input type="hidden" name="baris" value={muatan} />
    <Kolom label="Catatan perubahan" name="catatan" placeholder="Takaran dinaikkan jadi 16g" />
    <p class="text-xs text-stone-500">
      Menyimpan akan membuat versi baru. Versi lama tetap tersimpan sebagai riwayat.
    </p>
    <Tombol type="submit">Simpan sebagai versi baru</Tombol>
  </form>
</section>
```

- [ ] **Step 4: Uji manual**

Buat produk V60, tambahkan slot bean 15g + cup 1 pcs, simpan. Buka `/kasir` → V60 muncul sekali per lot bean bersisa, harganya berbeda per lot. Ubah takaran jadi 16g, simpan → versi 2 tercipta, versi 1 masih ada di tabel.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(web): katalog produk + editor resep berversi"
```

---

### Task 11: Riwayat transaksi

**Files:**
- Create: `src/routes/(app)/riwayat/+page.svelte`, `src/routes/(app)/riwayat/+page.server.ts`

**Interfaces:**
- Consumes: `riwayatTransaksi` (Task 8)
- Produces: rute `/riwayat`

- [ ] **Step 1: Tulis loader**

`src/routes/(app)/riwayat/+page.server.ts`:

```ts
import { riwayatTransaksi } from '$lib/services/transaksi';
import type { PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => ({
  transaksi: await riwayatTransaksi(locals.supabase, 50)
});
```

- [ ] **Step 2: Tulis halaman**

`src/routes/(app)/riwayat/+page.svelte`:

```svelte
<script lang="ts">
  import { rupiah, tanggalSingkat } from '$lib/domain/format';
  let { data } = $props();
</script>

<svelte:head><title>Riwayat — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-3 p-4">
  <h1 class="text-xl font-bold text-stone-900">Riwayat</h1>

  {#if data.transaksi.length === 0}
    <p class="text-stone-500">Belum ada transaksi.</p>
  {/if}

  <ul class="flex flex-col gap-2">
    {#each data.transaksi as t (t.id)}
      <li class="rounded-xl bg-white p-3 shadow-sm
                 {t.dibatalkan_pada ? 'opacity-50' : ''}">
        <div class="flex items-baseline justify-between">
          <span class="font-medium text-stone-900">{t.nomor}</span>
          <span class="font-semibold">{rupiah(t.total)}</span>
        </div>
        <p class="text-xs text-stone-500">
          {tanggalSingkat(t.terjadi_pada)} · {t.kas_wadah?.nama ?? '—'}
          {#if t.dibatalkan_pada} · <span class="text-red-600">dibatalkan</span>{/if}
        </p>
      </li>
    {/each}
  </ul>
</section>
```

- [ ] **Step 3: Verifikasi**

Run: `npm run cek && npm run test && npm run build`
Expected: semua lolos.

- [ ] **Step 4: Commit**

```bash
git add -A
git commit -m "feat(web): halaman riwayat transaksi"
```

---

### Task 12: Terapkan migration ke remote dan deploy preview

**Files:**
- Modify: `vercel.json`
- Create: `docs/plans/catatan-cutover.md`

**Interfaces:**
- Consumes: seluruh tahap 0b dan 1
- Produces: deployment preview di Vercel

Ini task pertama yang menyentuh project remote. Kerjakan hanya setelah seluruh test hijau.

- [ ] **Step 1: Pastikan semua hijau di lokal**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
npm run cek && npm run test && npm run build
```

Expected: semua lolos. Jangan lanjut kalau ada yang merah.

- [ ] **Step 2: Terapkan migration ke remote**

```bash
npx supabase@2.117.0 link --project-ref rnohilsczuqdcsquhpmp
npx supabase@2.117.0 db push --dry-run
```

Periksa keluaran `--dry-run`: **harus hanya berisi statement untuk tabel baru.** Kalau ada satu saja statement yang menyentuh `transactions`, `ingredients`, `menu_items`, `recipe_ingredients`, `books`, `expenses`, atau `app_settings` — **batalkan** dan cari penyebabnya.

Setelah yakin:

```bash
npx supabase@2.117.0 db push
```

- [ ] **Step 3: Verifikasi aplikasi lama masih hidup**

Buka aplikasi lama di browser, lakukan satu transaksi uji, pastikan tetap berfungsi. Tabel lama tidak boleh terpengaruh.

- [ ] **Step 4: Sesuaikan `vercel.json`**

Ganti isinya — konfigurasi lama untuk situs statis tidak berlaku lagi:

```json
{
  "framework": "sveltekit",
  "headers": [
    {
      "source": "/(.*)",
      "headers": [
        { "key": "X-Content-Type-Options", "value": "nosniff" },
        { "key": "X-Frame-Options", "value": "DENY" },
        { "key": "Referrer-Policy", "value": "strict-origin-when-cross-origin" },
        { "key": "Permissions-Policy", "value": "camera=(), microphone=(), geolocation=()" }
      ]
    }
  ]
}
```

- [ ] **Step 5: Set environment di Vercel**

```bash
npx vercel env add PUBLIC_SUPABASE_URL preview
npx vercel env add PUBLIC_SUPABASE_ANON_KEY preview
```

Isi dengan URL dan anon key project remote.

- [ ] **Step 6: Deploy preview**

```bash
npx vercel deploy
```

Buka URL preview. Login, buka shift, lakukan satu transaksi. Verifikasi di Supabase remote: satu baris `transaksi`, satu `stok_gerakan` per bahan, satu `kas_gerakan`.

- [ ] **Step 7: Tulis catatan cutover**

`docs/plans/catatan-cutover.md`:

```markdown
# Catatan cutover

Urutan yang dijalankan pada hari-H. Lihat spec §9.

## Sebelum hari-H

- [ ] Daftar bahan non-bean beserta harga per satuan sudah diinput
- [ ] Produk dan resep versi 1 sudah disusun untuk seluruh menu
- [ ] Buku dimasukkan sebagai bahan jenis `barang` + produk `harga_mode='tetap'`
- [ ] Harga tiap produk di sistem baru sudah dibandingkan dengan sistem lama,
      selisihnya nol

## Hari-H

- [ ] Aplikasi lama dijadikan read-only
- [ ] Ekspor arsip: transactions, transaction_items, expenses, ingredients,
      menu_items, recipe_ingredients, books, app_settings
- [ ] Timbang fisik seluruh lot bean → input sebagai stok_gerakan jenis `awal`
- [ ] Hitung fisik laci + cek saldo rekening → input sebagai kas_gerakan
      berkategori `saldo_awal` per wadah
- [ ] Buka shift pertama
- [ ] Arahkan domain ke deployment production
- [ ] Transaksi uji, lalu batalkan

## Setelah cutover

- [ ] Hapus file aplikasi lama dari repo (index.html, js/, pages/, *.css, android/)
- [ ] Cabut grant anon pada tabel lama
- [ ] Drop trigger trg_stock_decrement_on_sale (sudah tidak dipakai)
```

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "chore: terapkan schema ke remote, konfigurasi Vercel SvelteKit"
```

---

## Definisi selesai tahap 1

- [ ] `npm run cek`, `npm run test`, `npm run build` hijau
- [ ] Login, buka shift, jual, dan lihat riwayat berfungsi di deployment preview
- [ ] Satu penjualan menghasilkan tepat satu baris `stok_gerakan` per bahan (diperiksa manual di remote)
- [ ] Menekan simpan dua kali hanya menghasilkan satu transaksi
- [ ] Harga tiap produk sama dengan sistem lama untuk data yang sama
- [ ] Aplikasi lama masih berfungsi normal
- [ ] `docs/plans/catatan-cutover.md` sudah ada dan terisi
