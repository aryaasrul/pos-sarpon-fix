import { fail } from '@sveltejs/kit';
import { papanMenu, daftarWadah } from '$lib/services/kasir';
import { buatTransaksi, GagalTransaksi, type ItemTransaksi } from '$lib/services/transaksi';
import { shiftTerbuka } from '$lib/services/shift';
import { daftarBuku } from '$lib/services/buku';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
  const [menu, wadah, shift, buku] = await Promise.all([
    papanMenu(locals.supabase),
    daftarWadah(locals.supabase),
    shiftTerbuka(locals.supabase),
    daftarBuku(locals.supabase)
  ]);
  return {
    menu, wadah, adaShift: shift !== null,
    stokBuku: buku.filter((b) => b.aktif).map((b) => ({ produk_id: b.produk_id, stok: b.stok }))
  };
};

export const actions: Actions = {
  simpan: async ({ request, locals }) => {
    const data = await request.formData();
    const wadahId = Number(data.get('wadah_id'));
    const kunciIdem = String(data.get('kunci_idempotensi') ?? '');

    let items: ItemTransaksi[];
    try {
      items = JSON.parse(String(data.get('items') ?? '[]'));
    } catch {
      return fail(400, { pesan: 'Isi keranjang tidak terbaca', pastiDitolak: true });
    }

    if (!Array.isArray(items) || items.length === 0) return fail(400, { pesan: 'Keranjang harus berisi daftar produk', pastiDitolak: true });
    if (items.some((item) => !item || !Number.isSafeInteger(item.produk_id) || item.produk_id <= 0 || !Number.isInteger(item.qty) || item.qty <= 0 || item.qty > 2147483647 || (item.bahan_bean_id !== null && (!Number.isSafeInteger(item.bahan_bean_id) || item.bahan_bean_id <= 0)))) {
      return fail(400, { pesan: 'Produk, bean, dan jumlah dalam keranjang tidak valid', pastiDitolak: true });
    }
    if (!Number.isSafeInteger(wadahId) || wadahId <= 0) return fail(400, { pesan: 'Pilih metode pembayaran yang valid', pastiDitolak: true });
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(kunciIdem)) return fail(400, { pesan: 'Kunci transaksi tidak valid', pastiDitolak: true });

    try {
      const trx = await buatTransaksi(locals.supabase, items, wadahId, kunciIdem);
      return { pesan: `Tersimpan — ${trx.nomor}`, berhasil: true };
    } catch (e) {
      return fail(400, { pesan: (e as Error).message, pastiDitolak: e instanceof GagalTransaksi && e.pastiDitolak });
    }
  }
};
