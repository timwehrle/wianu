import assert from 'node:assert/strict';
import { test } from 'node:test';
import { services } from '../src/lib/services.ts';

test('each service has a distinct public URL and search snippet', () => {
	for (const field of ['slug', 'title', 'description'] as const) {
		const values = services.map((service) => service[field]);
		assert.equal(new Set(values).size, services.length, field);
	}
	for (const service of services) {
		assert.match(service.slug, /^[a-z0-9]+(-[a-z0-9]+)*$/);
		assert.ok(service.title.includes(service.name));
		assert.ok(service.description.includes(service.name));
	}
});

const origin = process.env.TEST_WEBSITE_URL;
test(
	'service pages are discoverable and rendered before hydration',
	{ skip: !origin },
	async () => {
		const sitemap = await (await fetch(new URL('/sitemap.xml', origin))).text();
		for (const service of services) {
			const path = '/' + service.slug;
			const canonical = 'https://wianu.com' + path;
			assert.ok(sitemap.includes(`<loc>${canonical}</loc>`), path);
			const response = await fetch(new URL(path, origin));
			assert.equal(response.status, 200);
			const html = await response.text();
			assert.ok(html.includes(`<title>${service.title}</title>`));
			assert.ok(html.includes(`rel="canonical" href="${canonical}"`));
			assert.ok(html.includes(`property="og:url" content="${canonical}"`));
			const preview = '/' + service.preview.image;
			assert.ok(
				html.includes(
					`property="og:image" content="https://wianu.com${preview}"`
				)
			);
			const image = await fetch(new URL(preview, origin), { method: 'HEAD' });
			assert.equal(image.status, 200);
			assert.equal(image.headers.get('content-type'), 'image/jpeg');
			const main = html.split('<main')[1].split('</main>')[0];
			assert.ok(main.includes(preview));
			assert.equal(main.match(/<h1\b/g)?.length, 1);
			assert.match(main, /href="(?:\.\/|\/)download"/);
			if (service.slug === 'hbo-max') {
				const steps = main.split('<ol')[1].split('</ol>')[0];
				assert.match(steps, /Add Other Website/);
				assert.match(steps, /Add Site/);
				assert.match(steps, /www\.hbomax\.com/);
				assert.doesNotMatch(steps, /select HBO Max and click Add Services/);
			}
			for (const { question, answer } of service.faq) {
				assert.ok(main.includes(question));
				assert.ok(main.includes(answer));
			}
			for (const other of services) {
				if (other !== service) {
					assert.ok(main.includes(`/${other.slug}"`));
				}
			}
		}
		assert.equal(
			(await fetch(new URL('/unknown-service', origin))).status,
			404
		);
	}
);
