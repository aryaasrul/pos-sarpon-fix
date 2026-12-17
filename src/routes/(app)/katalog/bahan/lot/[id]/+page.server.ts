import { error, fail, redirect } from '@sveltejs/kit';
import { bacaFormUbahLot } from '$lib/domain/varian-bean';
import { ambilLot, daftarVarian, ubahLot } from '$lib/services/varian-bean';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals, params }) => {
  const { peran } = await locals.sesiAman();
  if (peran !== 'owner') throw error(403, 'Hanya owner yang boleh mengubah lot bean');
  const id = Number(params.id);
  if (!Number.isSafeInteger(id) || id <= 0) throw error(404, 'Lot tidak ditemukan');

  const [lot, varian] = await Promise.all([ambilLot(locals.supabase, id), daftarVarian(locals.supabase)]);
  if (!lot) throw error(404, 'Lot tidak ditemukan');
  // Varian nonaktif tidak bisa dipilih, kecuali varian lot ini sendiri.
  return { lot, varian: varian.filter((v) => v.aktif || v.id === lot.varian_id) };
};

export const actions: Actions = {
  default: async ({ locals, request }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mengubah lot bean' });

    const hasil = bacaFormUbahLot(await request.formData());
    if (!hasil.ok) return fail(400, { pesan: hasil.pesan });
    try {
      await ubahLot(locals.supabase, hasil.nilai);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    throw redirect(303, '/katalog/bahan?lot_diubah=1');
  }
};
