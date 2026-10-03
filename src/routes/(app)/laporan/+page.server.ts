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
