import { error } from '@sveltejs/kit';
import { gerakanBahan } from '$lib/services/stok';
import type { PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ params, locals }) => {
  const id = Number(params.id);
  if (!Number.isFinite(id)) throw error(404, 'Bahan tidak ditemukan');

  const { data: bahan } = await locals.supabase
    .from('bahan').select('id, nama, satuan, roaster, proses, tgl_roast')
    .eq('id', id).maybeSingle();
  if (!bahan) throw error(404, 'Bahan tidak ditemukan');

  const { data: sisa } = await locals.supabase
    .from('v_stok_bahan').select('stok').eq('id', id).maybeSingle();

  return {
    bahan,
    sisa: Number(sisa?.stok ?? 0),
    gerakan: await gerakanBahan(locals.supabase, id)
  };
};
