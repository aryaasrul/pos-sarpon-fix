import { fail, error } from '@sveltejs/kit';
import { resepAktif, simpanVersiResep, type BarisResep } from '$lib/services/resep';
import { daftarBahan } from '$lib/services/bahan';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ params, locals }) => {
  const produkId = Number(params.id);
  if (!Number.isFinite(produkId)) throw error(404, 'Produk tidak ditemukan');

  const { data: produk } = await locals.supabase
    .from('produk').select('id, nama').eq('id', produkId).maybeSingle();
  if (!produk) throw error(404, 'Produk tidak ditemukan');

  const [resep, bahan] = await Promise.all([
    resepAktif(locals.supabase, produkId),
    daftarBahan(locals.supabase)
  ]);

  return { produk, resep, bahan: bahan.filter((b) => b.jenis !== 'bean') };
};

export const actions: Actions = {
  default: async ({ params, request, locals }) => {
    const d = await request.formData();
    const produkId = Number(params.id);

    let baris: BarisResep[];
    try {
      baris = JSON.parse(String(d.get('baris') ?? '[]'));
    } catch {
      return fail(400, { pesan: 'Isi resep tidak terbaca' });
    }

    if (baris.length === 0) return fail(400, { pesan: 'Resep tidak boleh kosong' });
    if (baris.filter((b) => b.peran === 'bean').length > 1) {
      return fail(400, { pesan: 'Hanya boleh ada satu slot bean' });
    }
    if (baris.some((b) => b.jumlah <= 0)) {
      return fail(400, { pesan: 'Jumlah tiap baris harus lebih dari nol' });
    }

    try {
      await simpanVersiResep(
        locals.supabase, produkId, baris,
        String(d.get('catatan') ?? '') || null
      );
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { pesan: 'Versi resep baru tersimpan', berhasil: true };
  }
};
