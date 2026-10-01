import type { LayoutServerLoad } from './$types';

export const load: LayoutServerLoad = async ({ locals }) => {
  const { user, peran } = await locals.sesiAman();
  return {
    user: user ? { id: user.id, email: user.email ?? null } : null,
    peran
  };
};
