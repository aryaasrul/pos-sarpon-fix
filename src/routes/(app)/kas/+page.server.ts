import { fail, redirect } from '@sveltejs/kit';
import {
  saldoKas, daftarKategori, gerakanKas, catatKas, transferKas, ringkasEkuitas, buatWadahKas
} from '$lib/services/kas';
import { bacaFormWadah } from '$lib/domain/stok-awal';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const { peran } = await locals.sesiAman();
  if (peran !== 'owner') throw redirect(303, '/kas/tutup');

  const [saldo, kategori, gerakan, ekuitas] = await Promise.all([
    saldoKas(locals.supabase),
    daftarKategori(locals.supabase),
    gerakanKas(locals.supabase, 60),
    ringkasEkuitas(locals.supabase)
  ]);
  return { saldo, kategori, gerakan, ekuitas };
};

export const actions: Actions = {
  catat: async ({ request, locals }) => {
    const d = await request.formData();
    const jumlah = Number(d.get('jumlah'));
    const kategori = String(d.get('kategori') ?? '');
    const wadahId = Number(d.get('wadah_id'));

    if (!kategori)                            return fail(400, { pesan: 'Pilih kategori' });
    if (!wadahId)                             return fail(400, { pesan: 'Pilih wadah' });
    if (!Number.isFinite(jumlah) || jumlah <= 0)
      return fail(400, { pesan: 'Jumlah harus lebih dari nol' });

    try {
      await catatKas(locals.supabase, wadahId, kategori, jumlah,
                     String(d.get('catatan') ?? '') || null);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { berhasil: true, pesan: 'Tercatat' };
  },

  transfer: async ({ request, locals }) => {
    const d = await request.formData();
    const dari = Number(d.get('dari'));
    const ke = Number(d.get('ke'));
    const jumlah = Number(d.get('jumlah'));

    if (dari === ke) return fail(400, { pesan: 'Wadah asal dan tujuan tidak boleh sama' });
    if (!Number.isFinite(jumlah) || jumlah <= 0)
      return fail(400, { pesan: 'Jumlah harus lebih dari nol' });

    try {
      await transferKas(locals.supabase, dari, ke, jumlah,
                        String(d.get('catatan') ?? '') || null);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { berhasil: true, pesan: 'Uang dipindahkan' };
  },

  /** Wadah baru beserta saldo awalnya (kategori saldo_awal, bukan pendapatan). */
  wadah: async ({ request, locals }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh membuat wadah kas' });

    const hasil = bacaFormWadah(await request.formData());
    if (!hasil.ok) return fail(400, { pesan: hasil.pesan });

    try {
      await buatWadahKas(locals.supabase, hasil.nilai);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { berhasil: true, pesan: 'Wadah tersimpan' };
  }
};
