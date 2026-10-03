import { fail } from '@sveltejs/kit';
import { saldoKas, tutupKasir } from '$lib/services/kas';
import { daftarWadah } from '$lib/services/kasir';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const { peran } = await locals.sesiAman();
  // K-3.1: tanggal diserver-side WIB. hariIni dipakai untuk query tutup_kasir
  // (yang menyimpan tanggal WIB), jadi harus WIB today, bukan UTC toISOString.
  const hariIni = new Date().toLocaleDateString('sv-SE', { timeZone: 'Asia/Jakarta' });

  // K-SALDO: saldo_kas() owner-only. Kasir tetap dapat daftar wadah (untuk
  // menutup), tapi tidak melihat saldo sistem di form terbuka.
  const [wadah, saldo] = await Promise.all([
    daftarWadah(locals.supabase),
    peran === 'owner' ? saldoKas(locals.supabase) : Promise.resolve([])
  ]);
  const { data: sudah } = await locals.supabase.from('tutup_kasir')
    .select('wadah_id, saldo_sistem, saldo_fisik, selisih')
    .eq('tanggal', hariIni);

  return {
    peran,
    hariIni,
    wadah,
    saldo,
    sudahDitutup: (sudah ?? []).map((r) => ({
      ...r,
      saldo_sistem: Number(r.saldo_sistem),
      saldo_fisik: Number(r.saldo_fisik),
      selisih: Number(r.selisih)
    }))
  };
};

export const actions: Actions = {
  default: async ({ request, locals }) => {
    const d = await request.formData();
    const wadahId = Number(d.get('wadah_id'));
    const fisik = Number(d.get('saldo_fisik'));

    if (!wadahId) return fail(400, { pesan: 'Wadah tidak dikenali' });
    if (!Number.isFinite(fisik) || fisik < 0) {
      return fail(400, { pesan: 'Hasil hitung tidak valid' });
    }

    try {
      const selisih = await tutupKasir(
        locals.supabase, wadahId, fisik, String(d.get('catatan') ?? '') || null
      );
      return {
        berhasil: true,
        pesan: selisih === 0
          ? 'Cocok — tidak ada selisih'
          : `Ditutup dengan selisih ${selisih > 0 ? 'lebih' : 'kurang'} ${Math.abs(selisih)}`
      };
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
  }
};
