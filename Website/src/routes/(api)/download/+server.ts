import { error } from '@sveltejs/kit';
import type { RequestHandler } from './$types';

function parseRelease(
	value: unknown
): { tag: string; assetNames: string[] } | null {
	if (typeof value !== 'object' || value === null || Array.isArray(value)) {
		return null;
	}

	const record = value as Record<string, unknown>;
	const tag = record.tag_name;

	if (typeof tag !== 'string') {
		return null;
	}

	const assets = Array.isArray(record.assets) ? record.assets : [];

	const assetNames = assets.flatMap((asset) => {
		if (typeof asset === 'object' && asset !== null && !Array.isArray(asset)) {
			const name = (asset as Record<string, unknown>).name;

			if (typeof name === 'string') {
				return [name];
			}
		}

		return [];
	});

	return { tag, assetNames };
}

export const GET: RequestHandler = async ({ fetch }) => {
	let response: Response;

	try {
		response = await fetch(
			'https://api.github.com/repos/timwehrle/Wianu/releases/latest',
			{
				headers: {
					Accept: 'application/vnd.github+json',
					'User-Agent': 'Wianu-website'
				}
			}
		);
	} catch {
		throw error(502, 'The Wianu download is temporarily unavailable.');
	}

	if (!response.ok) {
		throw error(
			response.status === 404 ? 404 : 502,
			'The Wianu download is unavailable.'
		);
	}

	const release = parseRelease(await response.json());
	const tag = release?.tag;

	if (!tag || !/^v\d+\.\d+\.\d+(?:[.-][A-Za-z0-9.-]+)?$/.test(tag)) {
		throw error(502, 'The latest Wianu release has an unexpected version.');
	}

	const archiveName = ['dmg', 'zip']
		.map((extension) => `Wianu-${tag.slice(1)}.${extension}`)
		.find((name) => release.assetNames.includes(name));

	if (!archiveName) {
		throw error(404, 'The latest Wianu release has no download available.');
	}

	return new Response(null, {
		status: 302,
		headers: {
			Location: `https://github.com/timwehrle/Wianu/releases/download/${tag}/${archiveName}`,
			'Cache-Control': 'no-store'
		}
	});
};
