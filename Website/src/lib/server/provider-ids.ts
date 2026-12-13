export function isDisneyPlusId(id: unknown): id is string {
	return (
		typeof id === 'string' &&
		/^entity-[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(id)
	);
}

export function isAppleTVId(id: unknown): id is string {
	return typeof id === 'string' && /^umc\.cmc\.[a-z0-9]{22,25}$/.test(id);
}

export function isNetflixId(id: unknown): id is string {
	return typeof id === 'string' && /^[0-9]{6,8}$/.test(id);
}

export function isPrimeVideoId(id: unknown): id is string {
	return typeof id === 'string' && /^0[A-Z0-9]{25}$/.test(id);
}

// HBO Max title pages use bare UUIDs. Episode playback IDs can differ.
export function isHBOMaxId(id: unknown): id is string {
	return (
		typeof id === 'string' &&
		/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(id)
	);
}
