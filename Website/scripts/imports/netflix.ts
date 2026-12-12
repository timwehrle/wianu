import { isNetflixId } from '../../src/lib/server/provider-ids.ts';
import { runImport } from './wikidata.ts';

const query = `SELECT DISTINCT ?property ?tmdb ?id WHERE {
  VALUES ?property { wdt:P4947 wdt:P4983 }
  ?item wdt:P1874 ?id ; ?property ?tmdb .
}`;

export const netflix = { key: 'netflix', query, validId: isNetflixId };

if (import.meta.main) {
	await runImport(netflix);
}
