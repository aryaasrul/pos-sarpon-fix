import { createServerClient } from '@supabase/ssr';
import type { DbSchema } from '$lib/server/supabase';
import { redirect, type Handle } from '@sveltejs/kit';
import { PUBLIC_SUPABASE_URL, PUBLIC_SUPABASE_ANON_KEY } from '$env/static/public';

const RUTE_PUBLIK = ['/masuk'];

export const handle: Handle = async ({ event, resolve }) => {
  event.locals.supabase = createServerClient<DbSchema>(PUBLIC_SUPABASE_URL, PUBLIC_SUPABASE_ANON_KEY, {
    cookies: {
      getAll: () => event.cookies.getAll(),
      setAll: (daftar) => {
        for (const { name, value, options } of daftar) {
          event.cookies.set(name, value, { ...options, path: '/' });
        }
      }
    }
  });

  // getUser() memverifikasi token ke server auth. getSession() hanya membaca
  // cookie tanpa verifikasi, jadi tidak boleh dipakai sendirian untuk otorisasi.
  // Hasil dihitung sekali per request lalu dipakai ulang: hooks, layout, dan
  // load/action halaman semuanya memanggil sesiAman(), dan tiap hitung = dua
  // query berurutan ke Supabase.
  let sesi: ReturnType<App.Locals['sesiAman']> | undefined;
  event.locals.sesiAman = () => (sesi ??= hitungSesi());

  const hitungSesi = async (): ReturnType<App.Locals['sesiAman']> => {
    const { data, error } = await event.locals.supabase.auth.getUser();
    if (error || !data.user) return { user: null, peran: null };

    const { data: baris } = await event.locals.supabase
      .from('pengguna')
      .select('peran')
      .eq('id', data.user.id)
      .maybeSingle();

    const peran = baris?.peran;
    return { user: data.user, peran: peran === 'owner' || peran === 'kasir' ? peran : null };
  };

  const { user } = await event.locals.sesiAman();
  const publik = RUTE_PUBLIK.some((r) => event.url.pathname.startsWith(r));

  if (!user && !publik) throw redirect(303, '/masuk');
  if (user && publik) throw redirect(303, '/kasir');

  return resolve(event, {
    filterSerializedResponseHeaders: (nama) => nama === 'content-range'
  });
};
