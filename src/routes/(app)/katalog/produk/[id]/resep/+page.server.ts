import { fail, error } from '@sveltejs/kit';
import { resepAktif, simpanVersiResep, hargaResep, type BarisResep } from '$lib/services/resep';
import { bahanDenganHarga } from '$lib/services/bahan';
import { aturHargaProduk } from '$lib/services/produk';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ params, locals }) => {
  const produkId = Number(params.id);
  if (!Number.isFinite(produkId)) throw error(404, 'Produk tidak ditemukan');

  const { data: produk } = await locals.supabase
    .from('produk').select('id, nama, biaya_lain, margin, pembulatan, harga_mode').eq('id', produkId).maybeSingle();
  if (!produk) throw error(404, 'Produk tidak ditemukan');

  const [resep, bahan, harga, sesi] = await Promise.all([
    resepAktif(locals.supabase, produkId),
    bahanDenganHarga(locals.supabase),
    hargaResep(locals.supabase, produkId),
    locals.sesiAman()
  ]);

  return { produk, resep, bahan: bahan.filter((b) => b.jenis !== 'bean' && b.aktif), harga, owner: sesi.peran === 'owner' };
};

export const actions: Actions = {
  simpan: async ({ params, request, locals }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mengubah resep' });
    const d = await request.formData();
    const produkId = Number(params.id);

    let baris: BarisResep[];
    try {
      baris = JSON.parse(String(d.get('baris') ?? '[]'));
    } catch {
      return fail(400, { pesan: 'Isi resep tidak terbaca' });
    }

    if (!Array.isArray(baris) || baris.length === 0) return fail(400, { pesan: 'Resep tidak boleh kosong' });
    if (baris.some((b) => !b || !['bean', 'tetap'].includes(b.peran) || !Number.isFinite(b.jumlah) || b.jumlah <= 0 || (b.peran === 'tetap' && (!Number.isSafeInteger(b.bahan_id) || Number(b.bahan_id) <= 0)))) return fail(400, { pesan: 'Pilih bahan dan isi takaran yang valid untuk setiap baris' });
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
  },
  harga: async ({ params, request, locals }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mengatur harga' });
    const d = await request.formData();
    const biaya_lain = Number(d.get('biaya_lain'));
    const margin = Number(d.get('margin')) / 100;
    const pembulatan = Number(d.get('pembulatan'));
    if (['biaya_lain','margin','pembulatan'].some((k) => !String(d.get(k) ?? '').trim()) || !Number.isFinite(biaya_lain) || biaya_lain < 0 || !Number.isFinite(margin) || margin < 0 || margin > 9.9999 || !Number.isSafeInteger(pembulatan) || pembulatan <= 0) return fail(400, { pesan: 'Isi biaya, persentase kenaikan, dan pembulatan yang valid' });
    try { await aturHargaProduk(locals.supabase, Number(params.id), { biaya_lain, margin, pembulatan }); }
    catch (e) { return fail(400, { pesan: (e as Error).message }); }
    return { pesan: 'Pengaturan harga tersimpan', berhasil: true };
  }
};
