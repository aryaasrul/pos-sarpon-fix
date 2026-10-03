import { shiftTerbuka } from '$lib/services/shift';
import type { PageServerLoad } from './$types';
export const load: PageServerLoad = async ({ locals }) => ({ shift: await shiftTerbuka(locals.supabase) });
