import { error, fail, redirect } from '@sveltejs/kit';
import { bacaFormBuku } from '$lib/domain/buku';
import { daftarBuku, simpanBuku } from '$lib/services/buku';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals, url }) => {
  const { peran } = await locals.sesiAman();
  if (peran !== 'owner') throw error(403, 'Hanya owner yang boleh mengelola buku');
  const id = url.searchParams.get('id');
  const buku = id ? (await daftarBuku(locals.supabase)).find((b) => b.bahan_id === Number(id)) ?? null : null;
  if (id && !buku) throw error(404, 'Buku tidak ditemukan');
  return { buku };
};

export const actions: Actions = {
  default: async ({ locals, request }) => {
    const { peran } = await locals.sesiAman();
    const d = await request.formData();
    const nilai = Object.fromEntries([...d].map(([k, v]) => [k, String(v)])) as Record<string, string>;
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mengelola buku', nilai });
    const hasil = bacaFormBuku(d);
    if (!hasil.ok) return fail(400, { pesan: hasil.pesan, nilai });
    try {
      await simpanBuku(locals.supabase, hasil.nilai);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message, nilai });
    }
    throw redirect(303, '/katalog/buku?tersimpan=1');
  }
};
