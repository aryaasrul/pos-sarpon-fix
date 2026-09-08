# Tahap 4 — Laporan Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Menjawab empat pertanyaan yang sekarang tidak bisa dijawab sistem: untung bersih sebenarnya, uang ada di mana, modal sudah balik berapa, dan lot mana yang menguntungkan. Termasuk memunculkan biaya susut yang selama ini tak terlihat.

**Architecture:** Seluruh agregasi di SQL sebagai function dan view; TypeScript hanya memanggil dan menampilkan. Laba rugi dihitung berbasis akrual (HPP dari yang terjual), arus kas berbasis kas — dua pertanyaan berbeda, dua perhitungan terpisah.

**Tech Stack:** SvelteKit 2, Svelte 5, TypeScript, Tailwind 4, PostgreSQL, pgTAP.

**Spec:** [`docs/specs/2026-09-08-rombak-pos-sveltekit-design.md`](../specs/2026-09-08-rombak-pos-sveltekit-design.md) §4.7

**Prasyarat:** Tahap 3 selesai.

> **Catatan:** plan ini ditulis sebelum tahap 1–3 dikerjakan. Segarkan dulu terhadap kondisi kode nyata sebelum dieksekusi.

## Global Constraints

- Berlaku seluruh Global Constraints tahap 1–3.
- **Seluruh agregasi di SQL.** Tidak ada penjumlahan laporan di TypeScript.
- **Transaksi yang dibatalkan dikecualikan** dari setiap laporan.
- **`persediaan`, `ekuitas`, dan `transfer` tidak masuk laba rugi.** Hanya `pendapatan` dan `beban`.
- **Beban dijumlahkan dengan `-sum(jumlah)`, bukan `sum(abs(jumlah))`** — kategori `selisih_kas` berarah dua arah, dan `abs()` akan salah menghitung kelebihan kas sebagai biaya.
- **Seluruh laporan hanya untuk owner.**

---

## Struktur file

```
supabase/
  migrations/<ts>_laporan.sql
  tests/16_laporan.sql
src/lib/services/laporan.ts
src/routes/(app)/laporan/
  +page.svelte  +page.server.ts          # laba rugi + arus kas
  lot/+page.svelte  lot/+page.server.ts  # untung per lot
```

---

### Task 1: Function dan view laporan

**Files:**
- Create: `supabase/migrations/<ts>_laporan.sql`
- Create: `supabase/tests/16_laporan.sql`

**Interfaces:**
- Consumes: `transaksi`, `transaksi_item`, `kas_gerakan`, `kas_kategori`, `stok_gerakan`, `harga_bahan()`
- Produces:
  - `public.nilai_susut(p_dari date, p_sampai date) returns numeric`
  - `public.laporan_laba_rugi(p_dari date, p_sampai date)` → `(pendapatan, hpp_terjual, laba_kotor, beban, susut, laba_bersih)`
  - `public.laporan_arus_kas(p_dari date, p_sampai date)` → `(kode, nama, tipe_akun, total)`
  - `public.v_untung_per_lot(lot_id, nama, pendapatan, hpp, laba, gelas, susut_gram)`

- [ ] **Step 1: Tulis test yang gagal**

`supabase/tests/16_laporan.sql`:

```sql
begin;
\i supabase/tests/_bantu.sql
select plan(6);

select has_function('public', 'laporan_laba_rugi', 'laporan_laba_rugi() ada');
select has_view('public', 'v_untung_per_lot', 'view v_untung_per_lot ada');

select tes_buat_pengguna('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'owner', 'owner');
insert into public.shift (dibuka_oleh) values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
insert into public.kas_wadah (id, nama, jenis) overriding system value
  values (620, 'Laci', 'tunai');

insert into public.bahan (id, nama, jenis, satuan, lacak_stok) overriding system value
  values (970, 'Gayo Lot Juli', 'bean', 'gram', true);
insert into public.bahan_harga (bahan_id, harga_satuan, berlaku_dari)
  values (970, 145.0000, current_date - 30);
insert into public.stok_gerakan (bahan_id, jenis, jumlah) values (970, 'beli', 1000);

insert into public.produk (id, nama, kategori, margin, pembulatan) overriding system value
  values (840, 'V60', 'manual brew', 0.30, 1000);
insert into public.resep_versi (id, produk_id, versi, berlaku_dari) overriding system value
  values (740, 840, 1, current_date - 30);
insert into public.resep_baris (resep_versi_id, peran, bahan_id, jumlah)
  values (740, 'bean', null, 15);

select tes_jadi('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
select public.buat_transaksi('[{"produk_id":840,"bahan_bean_id":970,"qty":2}]'::jsonb, 620);
-- HPP 15 × 145 = 2175 → jual ceil(2175 × 1.3 / 1000) × 1000 = 3000
-- 2 gelas: pendapatan 6000, hpp 4350, laba kotor 1650

select public.catat_kas(620, 'sewa', 1000, 'sewa uji');           -- beban 1000
select public.catat_kas(620, 'modal_masuk', 5000000, 'modal');    -- BUKAN pendapatan
select public.catat_kas(620, 'prive', 200000, 'ambil pribadi');   -- BUKAN beban
select public.catat_keluar_stok(970, 20, 'waste', 'dial-in');     -- susut 20 × 145 = 2900
reset role;

select is(
  (select pendapatan from public.laporan_laba_rugi(current_date - 1, current_date + 1)),
  6000::numeric, 'pendapatan hanya dari penjualan, bukan dari modal masuk'
);

select is(
  (select beban from public.laporan_laba_rugi(current_date - 1, current_date + 1)),
  1000::numeric, 'beban hanya sewa — prive tidak dihitung sebagai beban'
);

select is(
  (select susut from public.laporan_laba_rugi(current_date - 1, current_date + 1)),
  2900::numeric, 'susut 20 gram dinilai dengan harga lot'
);

-- 6000 − 4350 − 1000 − 2900 = −2250
select is(
  (select laba_bersih from public.laporan_laba_rugi(current_date - 1, current_date + 1)),
  -2250::numeric, 'laba bersih memotong beban dan susut'
);

select * from finish();
rollback;
```

- [ ] **Step 2: Jalankan test dan pastikan gagal**

Run: `npx supabase@2.117.0 test db`
Expected: FAIL — `laporan_laba_rugi() ada` gagal.

- [ ] **Step 3: Tulis migration**

```bash
npx supabase@2.117.0 migration new laporan
```

```sql
-- Nilai rupiah dari bean yang hilang tanpa penjualan: waste, sample, dan
-- selisih opname yang negatif. Angka ini tidak pernah terlihat di sistem lama —
-- bean-nya hilang dari stok tapi tidak pernah muncul sebagai biaya.
create function public.nilai_susut(p_dari date, p_sampai date)
returns numeric
language sql stable security invoker set search_path = public, pg_temp as $$
  select coalesce(sum(
    abs(g.jumlah) * coalesce(public.harga_bahan(g.bahan_id, g.terjadi_pada::date), 0)
  ), 0)
  from public.stok_gerakan g
  where g.terjadi_pada::date between p_dari and p_sampai
    and (g.jenis in ('waste','sample') or (g.jenis = 'opname' and g.jumlah < 0))
$$;

-- Laba rugi berbasis akrual: HPP dari yang TERJUAL, bukan dari yang DIBELI.
-- persediaan, ekuitas, dan transfer sengaja tidak ikut.
create function public.laporan_laba_rugi(p_dari date, p_sampai date)
returns table (
  pendapatan  numeric,
  hpp_terjual numeric,
  laba_kotor  numeric,
  beban       numeric,
  susut       numeric,
  laba_bersih numeric
)
language sql stable security invoker set search_path = public, pg_temp as $$
  with jual as (
    select coalesce(sum(ti.total), 0)                  as pendapatan,
           coalesce(sum(ti.hpp_satuan * ti.qty), 0)    as hpp
    from public.transaksi_item ti
    join public.transaksi t on t.id = ti.transaksi_id
    where t.dibatalkan_pada is null
      and t.terjadi_pada::date between p_dari and p_sampai
  ),
  bbn as (
    -- -sum(jumlah), BUKAN sum(abs(jumlah)): kategori selisih_kas berarah dua arah,
    -- dan abs() akan salah menghitung kelebihan kas sebagai biaya.
    select -coalesce(sum(k.jumlah), 0) as beban
    from public.kas_gerakan k
    join public.kas_kategori kk on kk.kode = k.kategori_kode
    where kk.tipe_akun = 'beban'
      and k.terjadi_pada::date between p_dari and p_sampai
  ),
  sst as (
    select public.nilai_susut(p_dari, p_sampai) as susut
  )
  select j.pendapatan,
         j.hpp,
         j.pendapatan - j.hpp,
         b.beban,
         s.susut,
         j.pendapatan - j.hpp - b.beban - s.susut
  from jual j, bbn b, sst s
$$;

-- Arus kas: murni gerakan uang, termasuk persediaan dan ekuitas.
-- "Untung" dan "ada uangnya" adalah dua pertanyaan berbeda.
create function public.laporan_arus_kas(p_dari date, p_sampai date)
returns table (kode text, nama text, tipe_akun text, total numeric)
language sql stable security invoker set search_path = public, pg_temp as $$
  select kk.kode, kk.nama, kk.tipe_akun, sum(k.jumlah)
  from public.kas_gerakan k
  join public.kas_kategori kk on kk.kode = k.kategori_kode
  where k.terjadi_pada::date between p_dari and p_sampai
  group by kk.kode, kk.nama, kk.tipe_akun
  order by kk.tipe_akun, kk.nama
$$;

-- Untung per lot bean — dimungkinkan karena satu lot = satu bahan
-- dengan satu harga permanen.
create view public.v_untung_per_lot with (security_invoker = true) as
select b.id as lot_id,
       b.nama,
       b.kelompok,
       coalesce(p.pendapatan, 0) as pendapatan,
       coalesce(p.hpp, 0)        as hpp,
       coalesce(p.laba, 0)       as laba,
       coalesce(p.gelas, 0)      as gelas,
       coalesce(s.susut_gram, 0) as susut_gram
from public.bahan b
left join lateral (
  select sum(ti.total)               as pendapatan,
         sum(ti.hpp_satuan * ti.qty) as hpp,
         sum(ti.laba)                as laba,
         sum(ti.qty)                 as gelas
  from public.transaksi_item ti
  join public.transaksi t on t.id = ti.transaksi_id
  where ti.bahan_bean_id = b.id and t.dibatalkan_pada is null
) p on true
left join lateral (
  select sum(abs(g.jumlah)) as susut_gram
  from public.stok_gerakan g
  where g.bahan_id = b.id
    and (g.jenis in ('waste','sample') or (g.jenis = 'opname' and g.jumlah < 0))
) s on true
where b.jenis = 'bean';

revoke execute on function public.nilai_susut(date, date)        from public;
revoke execute on function public.laporan_laba_rugi(date, date)  from public;
revoke execute on function public.laporan_arus_kas(date, date)   from public;
revoke all     on public.v_untung_per_lot                        from anon;

grant execute on function public.nilai_susut(date, date)         to authenticated;
grant execute on function public.laporan_laba_rugi(date, date)   to authenticated;
grant execute on function public.laporan_arus_kas(date, date)    to authenticated;
grant select   on public.v_untung_per_lot                        to authenticated;
```

- [ ] **Step 4: Jalankan test dan pastikan lolos**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
```

Expected: PASS, 6 test di `16_laporan.sql`.

- [ ] **Step 5: Commit**

```bash
git add supabase/
git commit -m "feat(db): laporan laba rugi, arus kas, untung per lot, nilai susut"
```

---

### Task 2: Service laporan

**Files:**
- Create: `src/lib/services/laporan.ts`

**Interfaces:**
- Consumes: function dan view Task 1
- Produces:
  - `labaRugi(db, dari, sampai): Promise<LabaRugi>`
  - `arusKas(db, dari, sampai): Promise<BarisArusKas[]>`
  - `untungPerLot(db): Promise<BarisLot[]>`

- [ ] **Step 1: Tulis service**

`src/lib/services/laporan.ts`:

```ts
import type { Db } from '$lib/server/supabase';

export type LabaRugi = {
  pendapatan: number; hpp_terjual: number; laba_kotor: number;
  beban: number; susut: number; laba_bersih: number;
};

export type BarisArusKas = {
  kode: string; nama: string;
  tipe_akun: 'pendapatan' | 'persediaan' | 'beban' | 'ekuitas' | 'transfer';
  total: number;
};

export type BarisLot = {
  lot_id: number; nama: string; kelompok: string | null;
  pendapatan: number; hpp: number; laba: number;
  gelas: number; susut_gram: number;
};

export async function labaRugi(db: Db, dari: string, sampai: string): Promise<LabaRugi> {
  const { data, error } = await db.rpc('laporan_laba_rugi', {
    p_dari: dari, p_sampai: sampai
  });
  if (error) throw new Error(`Gagal memuat laba rugi: ${error.message}`);

  const b = (data as LabaRugi[])[0];
  return {
    pendapatan: Number(b?.pendapatan ?? 0),
    hpp_terjual: Number(b?.hpp_terjual ?? 0),
    laba_kotor: Number(b?.laba_kotor ?? 0),
    beban: Number(b?.beban ?? 0),
    susut: Number(b?.susut ?? 0),
    laba_bersih: Number(b?.laba_bersih ?? 0)
  };
}

export async function arusKas(
  db: Db, dari: string, sampai: string
): Promise<BarisArusKas[]> {
  const { data, error } = await db.rpc('laporan_arus_kas', {
    p_dari: dari, p_sampai: sampai
  });
  if (error) throw new Error(`Gagal memuat arus kas: ${error.message}`);
  return (data as BarisArusKas[]).map((r) => ({ ...r, total: Number(r.total) }));
}

export async function untungPerLot(db: Db): Promise<BarisLot[]> {
  const { data, error } = await db.from('v_untung_per_lot')
    .select('lot_id, nama, kelompok, pendapatan, hpp, laba, gelas, susut_gram')
    .order('laba', { ascending: false });
  if (error) throw new Error(`Gagal memuat untung per lot: ${error.message}`);
  return (data as BarisLot[]).map((r) => ({
    ...r,
    pendapatan: Number(r.pendapatan), hpp: Number(r.hpp), laba: Number(r.laba),
    gelas: Number(r.gelas), susut_gram: Number(r.susut_gram)
  }));
}
```

- [ ] **Step 2: Verifikasi**

Run: `npm run tipe:db && npm run cek`
Expected: tanpa error.

- [ ] **Step 3: Commit**

```bash
git add -A
git commit -m "feat(web): service laporan"
```

---

### Task 3: Halaman laporan

**Files:**
- Create: `src/routes/(app)/laporan/+page.svelte`, `src/routes/(app)/laporan/+page.server.ts`
- Modify: `src/routes/(app)/+layout.svelte`

**Interfaces:**
- Consumes: `labaRugi`, `arusKas` (Task 2)
- Produces: rute `/laporan` (owner saja)

- [ ] **Step 1: Tulis loader**

`src/routes/(app)/laporan/+page.server.ts`:

```ts
import { error } from '@sveltejs/kit';
import { labaRugi, arusKas } from '$lib/services/laporan';
import type { PageServerLoad } from './$types';

function bulanIni(): { dari: string; sampai: string } {
  const kini = new Date();
  const awal = new Date(kini.getFullYear(), kini.getMonth(), 1);
  const akhir = new Date(kini.getFullYear(), kini.getMonth() + 1, 0);
  const iso = (d: Date) => d.toISOString().slice(0, 10);
  return { dari: iso(awal), sampai: iso(akhir) };
}

export const load: PageServerLoad = async ({ locals, url }) => {
  const { peran } = await locals.sesiAman();
  if (peran !== 'owner') throw error(403, 'Laporan hanya untuk owner');

  const bawaan = bulanIni();
  const dari = url.searchParams.get('dari') ?? bawaan.dari;
  const sampai = url.searchParams.get('sampai') ?? bawaan.sampai;

  const [laba, kas] = await Promise.all([
    labaRugi(locals.supabase, dari, sampai),
    arusKas(locals.supabase, dari, sampai)
  ]);

  return { dari, sampai, laba, kas };
};
```

- [ ] **Step 2: Tulis halaman**

`src/routes/(app)/laporan/+page.svelte`:

```svelte
<script lang="ts">
  import { rupiah } from '$lib/domain/format';
  let { data } = $props();

  const labelTipe: Record<string, string> = {
    pendapatan: 'Pemasukan penjualan',
    persediaan: 'Belanja persediaan',
    beban: 'Biaya operasional',
    ekuitas: 'Modal & prive',
    transfer: 'Pindah antar wadah'
  };

  const kelompokKas = $derived(
    Object.entries(
      data.kas.reduce<Record<string, typeof data.kas>>((peta, b) => {
        (peta[b.tipe_akun] ??= []).push(b);
        return peta;
      }, {})
    )
  );

  const bersihPositif = $derived(data.laba.laba_bersih >= 0);
</script>

<svelte:head><title>Laporan — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div class="flex items-center justify-between">
    <h1 class="text-xl font-bold text-stone-900">Laporan</h1>
    <a href="/laporan/lot" class="rounded-lg bg-stone-100 px-3 py-2 text-sm font-medium">
      Per lot
    </a>
  </div>

  <form method="GET" class="flex gap-2">
    <input name="dari" type="date" value={data.dari}
           class="flex-1 rounded-lg border border-stone-300 px-3 py-2 text-sm" />
    <input name="sampai" type="date" value={data.sampai}
           class="flex-1 rounded-lg border border-stone-300 px-3 py-2 text-sm" />
    <button type="submit" class="rounded-lg bg-stone-900 px-4 py-2 text-sm font-medium
                                 text-white">Lihat</button>
  </form>

  <div class="rounded-xl bg-white p-4 shadow-sm">
    <h2 class="mb-3 font-semibold text-stone-900">Laba rugi</h2>
    <dl class="flex flex-col gap-1.5 text-sm">
      <div class="flex justify-between">
        <dt class="text-stone-600">Pendapatan</dt>
        <dd class="font-medium">{rupiah(data.laba.pendapatan)}</dd>
      </div>
      <div class="flex justify-between">
        <dt class="text-stone-600">HPP terjual</dt>
        <dd class="font-medium">−{rupiah(data.laba.hpp_terjual)}</dd>
      </div>
      <div class="flex justify-between border-t border-stone-100 pt-1.5">
        <dt class="font-medium text-stone-900">Laba kotor</dt>
        <dd class="font-semibold">{rupiah(data.laba.laba_kotor)}</dd>
      </div>
      <div class="flex justify-between">
        <dt class="text-stone-600">Biaya operasional</dt>
        <dd class="font-medium">−{rupiah(data.laba.beban)}</dd>
      </div>
      <div class="flex justify-between">
        <dt class="text-stone-600">Susut & waste</dt>
        <dd class="font-medium text-red-600">−{rupiah(data.laba.susut)}</dd>
      </div>
      <div class="flex justify-between border-t border-stone-200 pt-2">
        <dt class="text-base font-bold text-stone-900">Laba bersih</dt>
        <dd class="text-base font-bold {bersihPositif ? 'text-green-700' : 'text-red-600'}">
          {rupiah(data.laba.laba_bersih)}
        </dd>
      </div>
    </dl>

    {#if data.laba.susut > 0}
      <p class="mt-3 rounded-lg bg-amber-50 px-3 py-2 text-xs text-amber-800">
        Susut {rupiah(data.laba.susut)} adalah bean yang hilang tanpa penjualan —
        dial-in, tumpah, sample, dan selisih opname. Di sistem lama angka ini tidak
        pernah muncul di mana pun.
      </p>
    {/if}
  </div>

  <div class="rounded-xl bg-white p-4 shadow-sm">
    <h2 class="mb-1 font-semibold text-stone-900">Arus kas</h2>
    <p class="mb-3 text-xs text-stone-500">
      Gerakan uang sebenarnya. Berbeda dari laba rugi: belanja persediaan dan modal
      ikut di sini, tapi tidak memengaruhi untung.
    </p>

    {#each kelompokKas as [tipe, baris] (tipe)}
      <div class="mb-3">
        <p class="mb-1 text-xs font-semibold uppercase tracking-wide text-stone-400">
          {labelTipe[tipe] ?? tipe}
        </p>
        <dl class="flex flex-col gap-1 text-sm">
          {#each baris as b (b.kode)}
            <div class="flex justify-between">
              <dt class="text-stone-600">{b.nama}</dt>
              <dd class="font-medium {b.total > 0 ? 'text-green-700' : 'text-stone-900'}">
                {rupiah(b.total)}
              </dd>
            </div>
          {/each}
        </dl>
      </div>
    {/each}

    {#if data.kas.length === 0}
      <p class="text-sm text-stone-500">Belum ada gerakan kas pada rentang ini.</p>
    {/if}
  </div>
</section>
```

- [ ] **Step 3: Tambahkan menu Laporan**

Di `src/routes/(app)/+layout.svelte`, sisipkan ke array `menu`:

```js
    { href: '/laporan', label: 'Laporan', owner: true },
```

Berbeda dari menu lain, entri ini `owner: true` sehingga tersembunyi bagi kasir.

- [ ] **Step 4: Uji manual**

Sebagai owner: buka `/laporan`. Verifikasi setoran modal **tidak** muncul di baris Pendapatan, dan prive **tidak** muncul di Biaya operasional — keduanya hanya muncul di Arus kas.

Catat waste satu lot, muat ulang. Verifikasi baris Susut & waste bertambah senilai gram × harga lot.

Sebagai kasir: buka `/laporan` langsung lewat URL. Verifikasi mendapat 403.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat(web): halaman laporan laba rugi & arus kas"
```

---

### Task 4: Untung per lot

**Files:**
- Create: `src/routes/(app)/laporan/lot/+page.svelte`, `src/routes/(app)/laporan/lot/+page.server.ts`

**Interfaces:**
- Consumes: `untungPerLot` (Task 2)
- Produces: rute `/laporan/lot` (owner saja)

- [ ] **Step 1: Tulis loader**

`src/routes/(app)/laporan/lot/+page.server.ts`:

```ts
import { error } from '@sveltejs/kit';
import { untungPerLot } from '$lib/services/laporan';
import type { PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const { peran } = await locals.sesiAman();
  if (peran !== 'owner') throw error(403, 'Laporan hanya untuk owner');

  return { lot: await untungPerLot(locals.supabase) };
};
```

- [ ] **Step 2: Tulis halaman**

`src/routes/(app)/laporan/lot/+page.svelte`:

```svelte
<script lang="ts">
  import { rupiah, gram } from '$lib/domain/format';
  let { data } = $props();

  const terpakai = $derived(data.lot.filter((l) => l.gelas > 0));
  const belum = $derived(data.lot.filter((l) => l.gelas === 0));

  function marginPersen(l: (typeof data.lot)[number]) {
    if (l.pendapatan === 0) return '—';
    return `${Math.round((l.laba / l.pendapatan) * 100)}%`;
  }
</script>

<svelte:head><title>Untung per lot — Toko Terang</title></svelte:head>

<section class="mx-auto flex max-w-lg flex-col gap-4 p-4">
  <div>
    <a href="/laporan" class="text-sm text-stone-500">← Laporan</a>
    <h1 class="text-xl font-bold text-stone-900">Untung per lot</h1>
    <p class="text-sm text-stone-500">
      Bisa dihitung karena tiap lot punya harga sendiri yang tidak pernah berubah.
    </p>
  </div>

  <ul class="flex flex-col gap-2">
    {#each terpakai as l (l.lot_id)}
      <li class="rounded-xl bg-white p-3 shadow-sm">
        <div class="flex items-baseline justify-between">
          <span class="font-medium text-stone-900">{l.nama}</span>
          <span class="font-semibold {l.laba >= 0 ? 'text-green-700' : 'text-red-600'}">
            {rupiah(l.laba)}
          </span>
        </div>
        <p class="text-xs text-stone-500">
          {l.gelas} gelas · omzet {rupiah(l.pendapatan)} · margin {marginPersen(l)}
        </p>
        {#if l.susut_gram > 0}
          <p class="mt-1 text-xs text-red-600">
            Susut {gram(l.susut_gram)} tidak terjual
          </p>
        {/if}
      </li>
    {/each}
  </ul>

  {#if belum.length > 0}
    <div>
      <h2 class="mb-2 text-sm font-semibold text-stone-500">Belum pernah terjual</h2>
      <ul class="flex flex-col gap-1">
        {#each belum as l (l.lot_id)}
          <li class="rounded-lg bg-white px-3 py-2 text-sm text-stone-600 shadow-sm">
            {l.nama}
            {#if l.susut_gram > 0}
              <span class="text-red-600"> · susut {gram(l.susut_gram)}</span>
            {/if}
          </li>
        {/each}
      </ul>
    </div>
  {/if}

  {#if data.lot.length === 0}
    <p class="text-stone-500">Belum ada lot bean.</p>
  {/if}
</section>
```

- [ ] **Step 3: Verifikasi**

Run: `npm run cek && npm run test && npm run build`
Expected: semua lolos.

- [ ] **Step 4: Commit**

```bash
git add -A
git commit -m "feat(web): laporan untung per lot bean"
```

---

### Task 5: Terapkan ke remote

**Files:** —

- [ ] **Step 1: Pastikan hijau di lokal**

```bash
npx supabase@2.117.0 db reset && npx supabase@2.117.0 test db
npm run cek && npm run test && npm run build
```

- [ ] **Step 2: Periksa dry-run lalu terapkan**

```bash
npx supabase@2.117.0 db push --dry-run
```

Keluaran harus hanya berisi function dan view laporan. Kalau ada `alter table` di luar itu, hentikan.

```bash
npx supabase@2.117.0 db push
npx vercel deploy --prod
```

- [ ] **Step 3: Bandingkan dengan kenyataan**

Buka `/laporan` untuk bulan berjalan. Bandingkan:
- Pendapatan dengan jumlah transaksi di `/riwayat`
- Laba bersih dengan perkiraanmu sendiri

Kalau ada selisih besar, telusuri lewat Arus kas — biasanya karena ada kategori yang salah pilih saat mencatat.

- [ ] **Step 4: Commit**

```bash
git add -A
git commit -m "chore: terapkan laporan ke remote"
```

---

## Definisi selesai tahap 4

- [ ] `npm run cek`, `npm run test`, `npm run build`, dan `supabase test db` hijau
- [ ] Setoran modal tidak muncul sebagai pendapatan
- [ ] Prive tidak muncul sebagai biaya
- [ ] Belanja bean tidak muncul di laba rugi, hanya di arus kas
- [ ] Transaksi yang dibatalkan tidak terhitung di laporan mana pun
- [ ] Susut & waste muncul sebagai baris biaya bernilai rupiah
- [ ] Untung per lot bisa dibaca dan angkanya masuk akal
- [ ] Kasir yang membuka `/laporan` mendapat 403

---

## Setelah tahap 4

Yang tersisa di luar lima tahap ini, sesuai spec §10 — dikerjakan hanya kalau memang dibutuhkan:

- Diskon
- Stok bahan non-bean
- Pelanggan, piutang, supplier, pembelian ber-PO, retur
- Snapshot saldo ledger (baru relevan di ratusan ribu baris)
