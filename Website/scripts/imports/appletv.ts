import { isAppleTVId } from '../../src/lib/server/provider-ids.ts';
import { runImport } from './wikidata.ts';

const query = `SELECT DISTINCT ?property ?tmdb ?id WHERE {
  VALUES (?source ?property) { (wdt:P9586 wdt:P4947) (wdt:P9751 wdt:P4983) }
  ?item ?source ?id ; ?property ?tmdb .
}`;

export const appletv = { key: 'appletv', query, validId: isAppleTVId };

if (import.meta.main) {
	await runImport(appletv);
}
