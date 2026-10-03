import { error, fail, redirect } from '@sveltejs/kit';
import { bahanDenganHarga, simpanNonBean, tanggalJakarta } from '$lib/services/bahan';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals, url }) => {
  const { peran } = await locals.sesiAman();
  const bahan = await bahanDenganHarga(locals.supabase, 'non_bean');
  const id = url.searchParams.get('id');
  const dipilih = id ? bahan.find((b) => b.id === Number(id)) : null;
  if (id && !dipilih) throw error(404, 'Bahan tidak ditemukan');
  const { data: riwayat, error: galat } = dipilih
    ? await locals.supabase.from('bahan_harga').select('id,harga_satuan,berlaku_dari,catatan').eq('bahan_id', dipilih.id).order('berlaku_dari', { ascending: false })
    : { data: [], error: null };
  if (galat) throw error(500, 'Riwayat harga tidak dapat dimuat');
  return { bahan, dipilih, owner: peran === 'owner', hariIni: tanggalJakarta(), riwayat: (riwayat ?? []).map((h) => ({ ...h, harga_satuan: Number(h.harga_satuan) })) };
};

export const actions: Actions = {
  default: async ({ locals, request }) => {
    const { peran } = await locals.sesiAman();
    if (peran !== 'owner') return fail(403, { pesan: 'Hanya owner yang boleh mengelola bahan', nilai: {} as Record<string, string> });
    const d = await request.formData();
    const nilai = Object.fromEntries(['id','nama','satuan','jumlah_kemasan','harga_total','berlaku_dari'].map((k) => [k, String(d.get(k) ?? '').trim()]));
    const id = nilai.id ? Number(nilai.id) : null;
    const hargaTotal = nilai.harga_total === '' ? null : Number(nilai.harga_total);
    const jumlahKemasan = nilai.jumlah_kemasan === '' ? null : Number(nilai.jumlah_kemasan);
    const tanggalValid = /^\d{4}-\d{2}-\d{2}$/.test(nilai.berlaku_dari) && !Number.isNaN(Date.parse(nilai.berlaku_dari)) && new Date(nilai.berlaku_dari).toISOString().slice(0,10) === nilai.berlaku_dari;
    const galat = (pesan: string) => fail(400, { pesan, nilai });
    if (!nilai.nama) return galat('Nama bahan wajib diisi');
    if (!['gram','ml','pcs'].includes(nilai.satuan)) return galat('Pilih satuan bahan');
    if (id !== null && (!Number.isSafeInteger(id) || id <= 0)) return galat('Bahan tidak valid');
    if (id === null && hargaTotal === null) return galat('Harga bahan baru wajib diisi');
    if (hargaTotal !== null && (!Number.isFinite(hargaTotal) || hargaTotal < 0 || jumlahKemasan === null || !Number.isFinite(jumlahKemasan) || jumlahKemasan <= 0 || !tanggalValid)) return galat('Isi harga, ukuran kemasan lebih dari nol, dan tanggal berlaku yang valid');
    try {
      await simpanNonBean(locals.supabase, { id, nama: nilai.nama, satuan: nilai.satuan, jumlahKemasan, hargaTotal, berlakuDari: nilai.berlaku_dari });
    } catch (e) { return galat((e as Error).message); }
    throw redirect(303, '/katalog/bahan/non-bean?tersimpan=1');
  }
};
