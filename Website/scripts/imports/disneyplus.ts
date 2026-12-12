import { isDisneyPlusId } from '../../src/lib/server/provider-ids.ts';
import { runImport } from './wikidata.ts';

const query = `SELECT DISTINCT ?property ?tmdb ?id WHERE {
  VALUES ?property { wdt:P4947 wdt:P4983 }
  ?item wdt:P13902 ?id ; ?property ?tmdb .
}`;

export const disneyplus = { key: 'disneyplus', query, validId: isDisneyPlusId };

if (import.meta.main) {
	await runImport(disneyplus);
}
