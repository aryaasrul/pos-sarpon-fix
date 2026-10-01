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
