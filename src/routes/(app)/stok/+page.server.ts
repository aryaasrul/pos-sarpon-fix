import { fail } from '@sveltejs/kit';
import { daftarStok, stokMenipis, catatOpname, catatKeluar } from '$lib/services/stok';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const [stok, menipis] = await Promise.all([
    daftarStok(locals.supabase),
    stokMenipis(locals.supabase)
  ]);
  return { stok, menipis };
};

export const actions: Actions = {
  opname: async ({ request, locals }) => {
    const d = await request.formData();
    const bahanId = Number(d.get('bahan_id'));
    const fisik = Number(d.get('jumlah_fisik'));

    if (!bahanId) return fail(400, { pesan: 'Bahan tidak dikenali' });
    if (!Number.isFinite(fisik) || fisik < 0) {
      return fail(400, { pesan: 'Hasil timbang tidak valid' });
    }

    try {
      const selisih = await catatOpname(
        locals.supabase, bahanId, fisik, String(d.get('catatan') ?? '') || null
      );
      return {
        berhasil: true,
        pesan: selisih === 0
          ? 'Cocok — tidak ada selisih'
          : `Opname tersimpan, selisih ${selisih > 0 ? '+' : ''}${selisih}`
      };
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
  },

  keluar: async ({ request, locals }) => {
    const d = await request.formData();
    const bahanId = Number(d.get('bahan_id'));
    const jumlah = Number(d.get('jumlah'));
    const jenis = String(d.get('jenis')) as 'waste' | 'sample';

    if (!bahanId) return fail(400, { pesan: 'Bahan tidak dikenali' });
    if (!Number.isFinite(jumlah) || jumlah <= 0) {
      return fail(400, { pesan: 'Jumlah harus lebih dari nol' });
    }
    if (jenis !== 'waste' && jenis !== 'sample') {
      return fail(400, { pesan: 'Jenis tidak dikenali' });
    }

    try {
      await catatKeluar(
        locals.supabase, bahanId, jumlah, jenis, String(d.get('catatan') ?? '') || null
      );
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { berhasil: true, pesan: jenis === 'waste' ? 'Waste tercatat' : 'Sample tercatat' };
  }
};
