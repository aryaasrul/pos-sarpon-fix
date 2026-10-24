import { error, fail, redirect } from '@sveltejs/kit';
import { bacaFormPembelian } from '$lib/domain/buku';
import { catatPembelianBuku, daftarBuku } from '$lib/services/buku';
import { daftarWadah } from '$lib/services/kasir';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals, url }) => {
  const { peran } = await locals.sesiAman();
  if (peran !== 'owner') throw error(403, 'Hanya owner yang boleh mencatat pembelian');
  const [semua, wadah] = await Promise.all([daftarBuku(locals.supabase), daftarWadah(locals.supabase)]);
  const buku = semua.find((b) => b.bahan_id === Number(url.searchParams.get('id')) && b.aktif);
  if (!buku) throw error(404, 'Buku tidak ditemukan');
  // Kunci dibuat di server saat halaman dimuat; setelah sukses (redirect) halaman
  // dimuat ulang dan kuncinya baru. Saat gagal, kunci dikembalikan ke form agar
  // retry memakai kunci yang sama.
  return { buku, wadah, kunci: crypto.randomUUID() };
};

export const actions: Actions = {
  default: async ({ locals, request }) => {
    const { peran } = await locals.sesiAman();
    const d = await request.formData();
    const nilai = Object.fromEntries([...d].map(([k, v]) => [k, String(v)])) as Record<string, string>;
    const kunci = nilai.kunci ?? '';
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mencatat pembelian', nilai, kunci });
    const hasil = bacaFormPembelian(d);
    if (!hasil.ok) return fail(400, { pesan: hasil.pesan, nilai, kunci });
    try {
      await catatPembelianBuku(locals.supabase, hasil.nilai);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message, nilai, kunci });
    }
    throw redirect(303, '/katalog/buku?tersimpan=1');
  }
};
