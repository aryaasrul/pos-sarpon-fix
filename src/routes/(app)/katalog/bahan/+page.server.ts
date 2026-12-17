import { fail } from '@sveltejs/kit';
import { daftarLotBean, bahanDenganHarga, catatPembelianBean } from '$lib/services/bahan';
import { daftarWadah } from '$lib/services/kasir';
import { catatStokAwalBean } from '$lib/services/stok-awal';
import { bacaFormStokAwalBean } from '$lib/domain/stok-awal';
import { bacaVarianId } from '$lib/domain/varian-bean';
import { daftarVarian } from '$lib/services/varian-bean';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals, url }) => {
  const [lot, nonBean, wadah, varian] = await Promise.all([
    daftarLotBean(locals.supabase),
    bahanDenganHarga(locals.supabase, 'non_bean'),
    daftarWadah(locals.supabase),
    daftarVarian(locals.supabase, { aktifSaja: true })
  ]);
  return { lot, nonBean, wadah, varian, lotDiubah: url.searchParams.has('lot_diubah') };
};

export const actions: Actions = {
  beliBean: async ({ request, locals }) => {
    const d = await request.formData();
    const gram = Number(d.get('gram'));
    const hargaTotal = Number(d.get('harga_total'));
    const nama = String(d.get('nama') ?? '').trim();

    const varianId = bacaVarianId(d);

    if (!nama)                            return fail(400, { pesan: 'Nama lot wajib diisi' });
    if (varianId === null)                return fail(400, { pesan: 'Pilih varian bean' });
    if (!Number.isFinite(gram) || gram <= 0)
      return fail(400, { pesan: 'Gram harus lebih dari nol' });
    if (!Number.isFinite(hargaTotal) || hargaTotal < 0)
      return fail(400, { pesan: 'Harga tidak valid' });

    try {
      await catatPembelianBean(locals.supabase, {
        nama,
        roaster:  String(d.get('roaster') ?? '') || null,
        proses:   String(d.get('proses') ?? '') || null,
        tglRoast: String(d.get('tgl_roast') ?? '') || null,
        varianId,
        gram,
        hargaTotal,
        wadahId: Number(d.get('wadah_id'))
      });
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { pesan: 'Lot tercatat — stok dan kas sudah diperbarui', berhasil: true };
  },

  /** Lot yang sudah ada di rak saat peralihan: stok + harga, tanpa gerakan kas. */
  stokAwalBean: async ({ request, locals }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mencatat stok awal' });

    const hasil = bacaFormStokAwalBean(await request.formData());
    if (!hasil.ok) return fail(400, { pesan: hasil.pesan });

    try {
      await catatStokAwalBean(locals.supabase, hasil.nilai);
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { berhasil: true, pesan: 'Stok awal lot tersimpan — stok bertambah, kas tidak berubah' };
  }
};
