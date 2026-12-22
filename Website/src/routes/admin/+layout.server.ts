import { isAdmin } from '#lib/server/admin-auth.js';
import type { LayoutServerLoad } from './$types';

export const load: LayoutServerLoad = ({ cookies, setHeaders }) => {
	setHeaders({ 'cache-control': 'private, no-store' });

	return { authenticated: isAdmin(cookies) };
};
