import { isPrimeVideoId } from '../../src/lib/server/provider-ids.ts';
import { runImport } from './wikidata.ts';

// All three properties contain mixed formats. Exclude regional 10-character
// ASINs, which don't reliably open at https://www.primevideo.com/detail/{id}.
const query = `SELECT DISTINCT ?property ?tmdb ?id WHERE {
  VALUES ?source { wdt:P8055 wdt:P14440 wdt:P14462 }
  VALUES ?property { wdt:P4947 wdt:P4983 }
  ?item ?source ?id ; ?property ?tmdb .
  FILTER(STRLEN(STR(?id)) != 10)
}`;

function normalizeId(value: string): string {
	const match =
		/^amzn1\.dv\.gti\.([a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12})$/i.exec(
			value
		);

	if (!match) {
		return value;
	}

	// Observed Prime detail IDs encode a leading 1 bit and the 128 UUID bits
	// in base 36. Keep leading zeroes in both the UUID and the 26-character ID.
	const hex = match[1].replaceAll('-', '');

	return BigInt('0x1' + hex)
		.toString(36)
		.toUpperCase()
		.padStart(26, '0');
}

export const primevideo = {
	key: 'primevideo',
	query,
	validId: isPrimeVideoId,
	normalizeId
};

if (import.meta.main) {
	await runImport(primevideo);
}
