import { fail } from '@sveltejs/kit';
import { daftarProduk, simpanProduk } from '$lib/services/produk';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => ({
  produk: await daftarProduk(locals.supabase)
});

export const actions: Actions = {
  simpan: async ({ request, locals }) => {
    const d = await request.formData();
    const mode = String(d.get('harga_mode')) as 'turunan' | 'tetap';
    const hargaTetap = d.get('harga_tetap') ? Number(d.get('harga_tetap')) : null;

    if (mode === 'tetap' && (hargaTetap === null || hargaTetap < 0)) {
      return fail(400, { pesan: 'Harga tetap wajib diisi untuk mode tetap' });
    }

    try {
      await simpanProduk(locals.supabase, {
        nama: String(d.get('nama') ?? '').trim(),
        kategori: String(d.get('kategori') ?? '').trim(),
        aktif: true,
        harga_mode: mode,
        harga_tetap: hargaTetap,
        margin: Number(d.get('margin') ?? 0.3),
        pembulatan: Number(d.get('pembulatan') ?? 1000),
        biaya_lain: Number(d.get('biaya_lain') ?? 0)
      });
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { pesan: 'Produk tersimpan', berhasil: true };
  }
};
