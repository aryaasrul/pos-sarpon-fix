import { riwayatTransaksi } from '$lib/services/transaksi';
import type { PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => ({
  transaksi: await riwayatTransaksi(locals.supabase, 50)
});
