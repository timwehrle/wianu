import { fetchLatestWeekly } from '#lib/server/weekly.js';
import type { PageServerLoad } from './$types';

export const load: PageServerLoad = ({ locals }) =>
	fetchLatestWeekly(locals.requestId);
