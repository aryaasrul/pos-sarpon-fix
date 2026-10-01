import { fail, redirect } from '@sveltejs/kit';
import type { Actions } from './$types';

export const actions: Actions = {
  default: async ({ request, locals }) => {
    const data = await request.formData();
    const email = String(data.get('email') ?? '');
    const sandi = String(data.get('sandi') ?? '');

    if (!email || !sandi) {
      return fail(400, { pesan: 'Email dan kata sandi wajib diisi', email });
    }

    const { error } = await locals.supabase.auth.signInWithPassword({
      email,
      password: sandi
    });

    if (error) {
      return fail(401, { pesan: 'Email atau kata sandi salah', email });
    }

    throw redirect(303, '/kasir');
  }
};
