import { fail } from '@sveltejs/kit';
import { papanMenu, daftarWadah } from '$lib/services/kasir';
import { buatTransaksi, type ItemTransaksi } from '$lib/services/transaksi';
import { shiftTerbuka } from '$lib/services/shift';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const [menu, wadah, shift] = await Promise.all([
    papanMenu(locals.supabase),
    daftarWadah(locals.supabase),
    shiftTerbuka(locals.supabase)
  ]);
  return { menu, wadah, adaShift: shift !== null };
};

export const actions: Actions = {
  simpan: async ({ request, locals }) => {
    const data = await request.formData();
    const wadahId = Number(data.get('wadah_id'));
    const kunciIdem = String(data.get('kunci_idempotensi') ?? '');

    let items: ItemTransaksi[];
    try {
      items = JSON.parse(String(data.get('items') ?? '[]'));
    } catch {
      return fail(400, { pesan: 'Isi keranjang tidak terbaca' });
    }

    if (items.length === 0) return fail(400, { pesan: 'Keranjang masih kosong' });
    if (!wadahId)          return fail(400, { pesan: 'Pilih metode pembayaran' });
    if (!kunciIdem)        return fail(400, { pesan: 'Kunci idempotensi hilang' });

    try {
      const trx = await buatTransaksi(locals.supabase, items, wadahId, kunciIdem);
      return { pesan: `Tersimpan — ${trx.nomor}`, berhasil: true };
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
  }
};
