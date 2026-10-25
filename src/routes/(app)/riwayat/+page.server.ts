import { fail } from '@sveltejs/kit';
import { riwayatTransaksi, batalkanTransaksi } from '$lib/services/transaksi';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const [transaksi, sesi] = await Promise.all([
    riwayatTransaksi(locals.supabase, 50), locals.sesiAman()
  ]);
  return { transaksi, owner: sesi.peran === 'owner' };
};

export const actions: Actions = {
  batalkan: async ({ request, locals }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh membatalkan transaksi' });
    const d = await request.formData();
    const transaksiId = Number(d.get('transaksi_id'));
    const alasan = String(d.get('alasan') ?? '').trim();
    if (!Number.isSafeInteger(transaksiId) || transaksiId <= 0) return fail(400, { pesan: 'Transaksi tidak valid' });
    if (!alasan || d.get('konfirmasi') !== 'ya') return fail(400, { pesan: 'Isi alasan dan konfirmasi pembatalan', transaksiId, alasan });
    try {
      await batalkanTransaksi(locals.supabase, transaksiId, alasan);
      return { berhasil: true, pesan: 'Transaksi dibatalkan. Stok dan kas sudah dikoreksi.', transaksiId };
    } catch (e) {
      return fail(400, { pesan: (e as Error).message, transaksiId, alasan });
    }
  }
};
