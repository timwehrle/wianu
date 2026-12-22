import assert from 'node:assert/strict';
import { test } from 'node:test';
import { searchMedia } from '../src/routes/admin/search.ts';

test('admin search distinguishes films and series with the same TMDB ID', async () => {
	const results = await searchMedia(async (url) => {
		assert.equal(
			new URL(String(url), 'http://localhost').searchParams.get('query'),
			'A & B'
		);

		return Response.json({
			results: [
				{
					media_type: 'movie',
					id: 42,
					title: 'Film',
					release_date: '1999-01-02',
					poster_path: '/film.jpg'
				},
				{
					media_type: 'tv',
					id: 42,
					name: 'Series',
					first_air_date: '2022-01-01'
				},
				{ media_type: 'person', id: 9, name: 'Actor' },
				{ media_type: 'movie', id: 0, title: 'Invalid' },
				{ media_type: 'tv', id: 5 }
			]
		});
	}, 'A & B');

	assert.deepEqual(
		results?.map((item) => [
			item.key,
			item.title,
			item.releaseDate,
			item.posterPath
		]),
		[
			['movie/42', 'Film', '1999-01-02', '/film.jpg'],
			['tv/42', 'Series', '2022-01-01', null]
		]
	);
});

test('admin search distinguishes an empty result from a failed request', async () => {
	assert.deepEqual(
		await searchMedia(async () => Response.json({ results: [] }), 'test'),
		[]
	);
	assert.equal(
		await searchMedia(async () => new Response(null, { status: 503 }), 'test'),
		null
	);
});
