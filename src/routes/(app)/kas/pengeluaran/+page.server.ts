import { fail, redirect } from '@sveltejs/kit';
import { daftarKategori, catatKas } from '$lib/services/kas';
import { daftarWadah } from '$lib/services/kasir';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const { peran } = await locals.sesiAman();
  if (peran !== 'owner') throw redirect(303, '/kas/tutup');
  const [kategori, wadah] = await Promise.all([daftarKategori(locals.supabase), daftarWadah(locals.supabase)]);
  return { kategori: kategori.filter((k) => ['beban','persediaan'].includes(k.tipe_akun)), wadah };
};
export const actions: Actions = {
  default: async ({ locals, request }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mencatat pengeluaran', nilai: {} as Record<string, string> });
    const d = await request.formData();
    const nilai = Object.fromEntries(['kategori','wadah_id','jumlah','catatan'].map((k) => [k, String(d.get(k) ?? '').trim()]));
    const jumlah = Number(nilai.jumlah), wadahId = Number(nilai.wadah_id);
    const galat = (pesan: string) => fail(400, { pesan, nilai });
    if (!nilai.jumlah || !Number.isFinite(jumlah) || jumlah <= 0) return galat('Jumlah pengeluaran harus lebih dari nol');
    if (!Number.isSafeInteger(wadahId) || wadahId <= 0) return galat('Pilih wadah pembayaran');
    const kategori = await daftarKategori(locals.supabase);
    if (!kategori.some((k) => k.kode === nilai.kategori && ['beban','persediaan'].includes(k.tipe_akun))) return galat('Pilih kategori pengeluaran yang valid');
    try { await catatKas(locals.supabase, wadahId, nilai.kategori, jumlah, nilai.catatan || null); }
    catch (e) { return galat((e as Error).message); }
    throw redirect(303, '/kas?tersimpan=pengeluaran');
  }
};
