import { error, fail, redirect } from '@sveltejs/kit';
import { bacaFormStokAwalBuku } from '$lib/domain/stok-awal';
import { catatStokAwalBuku, daftarBukuStokAwal } from '$lib/services/stok-awal';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const { peran } = await locals.sesiAman();
  if (peran !== 'owner') throw error(403, 'Hanya owner yang boleh mencatat stok awal');
  return { buku: await daftarBukuStokAwal(locals.supabase) };
};

export const actions: Actions = {
  default: async ({ locals, request }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mencatat stok awal' });

    const hasil = bacaFormStokAwalBuku(await request.formData());
    if (!hasil.ok) return fail(400, { pesan: hasil.pesan });

    let n: number;
    try {
      n = await catatStokAwalBuku(locals.supabase, hasil.nilai);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    throw redirect(303, `/katalog/buku?stok_awal=${n}`);
  }
};
