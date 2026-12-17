import { error, fail } from '@sveltejs/kit';
import { bacaFormVarian } from '$lib/domain/varian-bean';
import { daftarVarian, simpanVarian } from '$lib/services/varian-bean';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const { peran } = await locals.sesiAman();
  if (peran !== 'owner') throw error(403, 'Hanya owner yang boleh mengelola varian bean');
  return { varian: await daftarVarian(locals.supabase) };
};

export const actions: Actions = {
  default: async ({ locals, request }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mengelola varian bean' });

    const hasil = bacaFormVarian(await request.formData());
    if (!hasil.ok) return fail(400, { pesan: hasil.pesan });
    try {
      await simpanVarian(locals.supabase, hasil.nilai);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { berhasil: true, pesan: 'Varian tersimpan' };
  }
};
