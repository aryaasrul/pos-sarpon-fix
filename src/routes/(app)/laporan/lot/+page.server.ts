import { error } from '@sveltejs/kit';
import { untungPerLot } from '$lib/services/laporan';
import type { PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const { peran } = await locals.sesiAman();
  if (peran !== 'owner') throw error(403, 'Laporan hanya untuk owner');

  return { lot: await untungPerLot(locals.supabase) };
};
