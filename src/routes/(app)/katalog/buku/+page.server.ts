import { fail } from '@sveltejs/kit';
import { daftarBuku, simpanBuku } from '$lib/services/buku';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals, url }) => {
  const { peran } = await locals.sesiAman();
  const semua = await daftarBuku(locals.supabase);
  const owner = peran === 'owner';
  // Harga beli hanya untuk owner: kasir tidak boleh menerimanya di data halaman.
  const buku = owner ? semua : semua.filter((b) => b.aktif).map((b) => ({ ...b, harga_beli: null }));
  const stokAwal = Number(url.searchParams.get('stok_awal'));
  return {
    buku, owner, tersimpan: url.searchParams.has('tersimpan'),
    stokAwal: Number.isSafeInteger(stokAwal) && stokAwal > 0 ? stokAwal : null
  };
};

export const actions: Actions = {
  ubahAktif: async ({ locals, request }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mengelola buku' });
    const d = await request.formData();
    const id = Number(d.get('buku_id'));
    if (!Number.isSafeInteger(id) || id <= 0) return fail(400, { pesan: 'Buku tidak valid' });
    const aktif = d.get('aktif') === 'ya';
    const buku = (await daftarBuku(locals.supabase)).find((b) => b.bahan_id === id);
    if (!buku) return fail(404, { pesan: 'Buku tidak ditemukan' });
    try {
      await simpanBuku(locals.supabase, {
        id, judul: buku.judul, penulis: buku.penulis, isbn: buku.isbn,
        hargaBeli: null, hargaJual: buku.harga_jual, aktif
      });
    } catch (e) {
      return fail(400, { pesan: (e as Error).message });
    }
    return { berhasil: true, pesan: aktif ? 'Buku diaktifkan' : 'Buku dinonaktifkan' };
  }
};
