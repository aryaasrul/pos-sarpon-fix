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
    const nama = String(d.get('nama') ?? '').trim();
    const kategori = String(d.get('kategori') ?? '').trim();
    const margin = Number(d.get('margin') ?? 30) / 100;
    const pembulatan = Number(d.get('pembulatan') ?? 1000);
    const biayaLain = Number(d.get('biaya_lain') ?? 0);

    if (!nama || !kategori || !['turunan', 'tetap'].includes(mode)) {
      return fail(400, { pesan: 'Isi nama, kategori, dan penentuan harga yang valid' });
    }
    if (['margin', 'pembulatan', 'biaya_lain'].some((k) => d.has(k) && !String(d.get(k) ?? '').trim()) || !Number.isFinite(margin) || margin < 0 || margin > 9.9999 || !Number.isSafeInteger(pembulatan) || pembulatan <= 0 || !Number.isFinite(biayaLain) || biayaLain < 0) {
      return fail(400, { pesan: 'Isi persentase kenaikan, pembulatan, dan biaya lain yang valid' });
    }

    if (mode === 'tetap' && (!String(d.get('harga_tetap') ?? '').trim() || hargaTetap === null || !Number.isFinite(hargaTetap) || hargaTetap < 0)) {
      return fail(400, { pesan: 'Harga tetap wajib diisi untuk mode tetap' });
    }

    try {
      await simpanProduk(locals.supabase, {
        nama,
        kategori,
        aktif: true,
        harga_mode: mode,
        harga_tetap: mode === 'tetap' ? hargaTetap : null,
        margin,
        pembulatan,
        biaya_lain: biayaLain
      });
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { pesan: 'Produk tersimpan', berhasil: true };
  }
};
