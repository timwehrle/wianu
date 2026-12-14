/* exported createContinueWatchingReader */
function createContinueWatchingReader(
	_schedule,
	setProfileID,
	publishProfileQueue
) {
	let requestSequence = 0;
	let lastResponse = 0;
	const currentProfile = () => {
		const id =
			globalThis.netflix?.reactContext?.models?.memberContext?.data?.userInfo
				?.userGuid;

		return typeof id === 'string' && id.trim() && id.length <= 150 ? id : null;
	};
	const isHome = () => /^\/browse\/?$/.test(location.pathname);
	const graphQLURL = (value) => {
		try {
			const url = new URL(value, location.href);

			return url.origin === 'https://www.netflix.com' &&
				url.pathname === '/graphql'
				? url
				: null;
		} catch (_) {
			return null;
		}
	};

	const requestOperation = (url, body) => {
		if (url.searchParams.get('operationName') === 'GetBrowsePage') {
			return { name: 'GetBrowsePage' };
		}

		if (typeof body !== 'string') {
			return null;
		}

		try {
			const request = JSON.parse(body);

			if (request?.operationName === 'GetBrowsePage') {
				return { name: 'GetBrowsePage' };
			}

			const ids = request?.variables?.unifiedEntityIds;

			if (
				request?.operationName === 'MiniModalQuery' &&
				Array.isArray(ids) &&
				ids.length > 0 &&
				ids.length <= 100 &&
				ids.every((id) => typeof id === 'string' && /^Video:\d{1,20}$/.test(id))
			) {
				return { name: 'MiniModalQuery', ids: new Set(ids) };
			}
		} catch (_) {}

		return null;
	};

	const episodeDetails = (episode, season) => {
		const number = episode?.number;

		if (
			!Number.isSafeInteger(season) ||
			season < 0 ||
			!Number.isSafeInteger(number) ||
			number < 0
		) {
			return null;
		}

		return {
			episodeMetadataKnown: true,
			season,
			episode: number,
			episodeTitle:
				typeof episode.title === 'string'
					? episode.title.trim().slice(0, 500) || null
					: null
		};
	};

	// Preview data can label an exact episode, but only browse data defines the queue.
	const previews = new Map();
	let queue;
	const publish = () => {
		const entries = queue.entries.map((entry) => {
			const preview = previews.get(entry.id);

			if (
				!preview ||
				entry.episodeMetadataKnown ||
				preview.episodeID !== entry.episodeID
			) {
				return entry;
			}

			return { ...entry, ...preview.details };
		});

		publishProfileQueue({ ...queue, entries });
	};

	const capturePreview = (json, requested, sequence) => {
		const entities = json?.data?.unifiedEntities;

		if (!Array.isArray(entities)) {
			return;
		}

		let changed = false;

		for (const entity of entities.slice(0, 100)) {
			const id = String(entity?.videoId ?? '');
			const episode = entity?.currentEpisode;
			const episodeID = String(episode?.videoId ?? '');

			if (
				entity?.__typename !== 'Show' ||
				!requested.has('Video:' + id) ||
				!/^\d{1,20}$/.test(episodeID) ||
				previews.get(id)?.sequence > sequence
			) {
				continue;
			}

			const details = episodeDetails(episode, episode.parentSeason?.number);

			if (!details) {
				continue;
			}

			// Preview requests can precede the shelf or refer to unrelated recommendations.
			if (previews.size >= 100 && !previews.has(id)) {
				previews.delete(previews.keys().next().value);
			}

			previews.set(id, { episodeID, details, sequence });
			changed ||= queue?.entries.some(
				(entry) => entry.id === id && entry.episodeID === episodeID
			);
		}

		const profile = currentProfile();

		if (changed && queue && (!profile || profile === queue.profileID)) {
			publish();
		}
	};

	const readEntry = (node, resolve) => {
		const entity = resolve(node?.unifiedEntity);
		const videoID = String(entity?.videoId ?? '');
		const title = node?.displayString;

		if (
			node?.__typename !== 'PinotContinueWatchingEntityTreatment' ||
			!/^\d{1,20}$/.test(videoID) ||
			typeof title !== 'string' ||
			!title.trim()
		) {
			return null;
		}

		const episode =
			entity.__typename === 'Show' ? resolve(entity.currentEpisode) : null;
		const playable = entity.__typename === 'Show' ? episode : entity;
		const episodeID = String(episode?.videoId ?? '');
		const details = episodeDetails(
			episode,
			resolve(episode?.parentSeason)?.number
		);
		const bookmark = playable?.bookmark?.position;
		const position =
			typeof bookmark === 'number' ? bookmark : bookmark?.parsedValue;
		const runtime = playable?.runtimeSec;

		return {
			id: videoID,
			title: title.trim().slice(0, 500),
			url: 'https://www.netflix.com/title/' + videoID,
			progress:
				Number.isFinite(position) &&
				Number.isFinite(runtime) &&
				runtime > 0 &&
				position >= 0 &&
				position <= runtime
					? position / runtime
					: null,
			episodeID: /^\d{1,20}$/.test(episodeID) ? episodeID : null,
			episodeMetadataKnown: entity.__typename === 'Movie',
			...details
		};
	};

	const captureBrowse = (data, requestPage, sequence, cache) => {
		const resolve = (value) =>
			cache && value?.__ref ? cache[value.__ref] : value;
		const id = resolve(data?.currentProfile)?.guid;
		const activeProfile = currentProfile();

		if (
			requestPage !== location.href ||
			(activeProfile && id !== activeProfile) ||
			sequence < lastResponse ||
			typeof id !== 'string' ||
			!id.trim() ||
			id.length > 150
		) {
			return;
		}

		lastResponse = sequence;

		if (queue && queue.profileID !== id) {
			queue = null;
			previews.clear();
		}

		setProfileID(id);

		const sections = data?.page?.sections?.edges;

		if (!Array.isArray(sections)) {
			return;
		}

		const shelves = sections
			.map((edge) => resolve(edge?.node))
			.filter(
				(section) =>
					Array.isArray(section?.entities?.edges) &&
					section.entities.edges.some(
						(edge) =>
							resolve(edge?.node)?.__typename ===
							'PinotContinueWatchingEntityTreatment'
					)
			);

		if (shelves.length !== 1) {
			return;
		}

		const connection = shelves[0].entities;

		if (connection.edges.length > 100) {
			return;
		}

		const entries = connection.edges.map((edge) =>
			readEntry(resolve(edge?.node), resolve)
		);

		if (entries.some((entry) => !entry)) {
			return;
		}

		const ids = new Set(entries.map((entry) => entry.id));
		const { totalCount, pageInfo } = connection;
		const startsAtBeginning = isHome() && pageInfo?.hasPreviousPage !== true;
		const hasNextPage = pageInfo?.hasNextPage;
		// Require at least one sign of completeness and agreement from any other pagination field.
		const complete =
			startsAtBeginning &&
			(hasNextPage === false || totalCount === entries.length) &&
			(hasNextPage == null || hasNextPage === false) &&
			(totalCount == null || totalCount === entries.length) &&
			ids.size === entries.length;

		queue = { profileID: id, entries, partial: !complete, startsAtBeginning };
		publish();
	};

	// Initial loads can embed the GraphQL result without making a GetBrowsePage request.
	const initialPage = location.href;
	const cachedField = (record, name) => {
		const keys = Object.keys(record ?? {}).filter(
			(key) => key === name || key.startsWith(name + '(')
		);

		return keys.length === 1 ? record[keys[0]] : null;
	};
	const readInitialPage = () => {
		if (!isHome() || lastResponse > 0) {
			return;
		}

		const cache = globalThis.netflix?.reactContext?.models?.graphql?.data;
		const root = cache?.ROOT_QUERY;
		const page = cachedField(root, 'pinotBrowsePage');
		const sections = cachedField(cache?.[page?.__ref], 'sections');

		if (sections) {
			captureBrowse(
				{ currentProfile: root.currentProfile, page: { sections } },
				initialPage,
				0,
				cache
			);
		}
	};

	document.addEventListener('DOMContentLoaded', readInitialPage, {
		once: true
	});

	const captureResponse = (json, operation, page, sequence) => {
		if (operation.name === 'GetBrowsePage') {
			captureBrowse(json?.data, page, sequence);
		} else {
			capturePreview(json, operation.ids, sequence);
		}
	};

	const originalFetch = globalThis.fetch;

	globalThis.fetch = function (...args) {
		const url = graphQLURL(args[0]?.url ?? args[0]);

		if (!url) {
			return originalFetch.apply(this, args);
		}

		let operation = requestOperation(url, args[1]?.body);

		if (
			!operation &&
			args[0] instanceof Request &&
			args[1]?.body === undefined
		) {
			try {
				operation = args[0]
					.clone()
					.text()
					.then(
						(body) => requestOperation(url, body),
						() => null
					);
			} catch (_) {}
		}

		if (!operation) {
			return originalFetch.apply(this, args);
		}

		const requestPage = location.href;
		const sequence = ++requestSequence;

		return originalFetch.apply(this, args).then(async (response) => {
			const requested = await operation;

			if (
				response.ok &&
				(!response.url || graphQLURL(response.url)) &&
				requested
			) {
				try {
					response
						.clone()
						.json()
						.then((json) =>
							captureResponse(json, requested, requestPage, sequence)
						)
						.catch(() => {});
				} catch (_) {}
			}

			return response;
		});
	};

	const requestURLs = new WeakMap();
	const originalOpen = XMLHttpRequest.prototype.open;

	XMLHttpRequest.prototype.open = function (...args) {
		requestURLs.set(this, graphQLURL(args[1]));

		return originalOpen.apply(this, args);
	};

	const originalSend = XMLHttpRequest.prototype.send;

	XMLHttpRequest.prototype.send = function (...args) {
		const url = requestURLs.get(this);
		const requested = url && requestOperation(url, args[0]);

		if (requested) {
			const requestPage = location.href;
			const sequence = ++requestSequence;

			this.addEventListener(
				'load',
				() => {
					if (this.status !== 200 || !graphQLURL(this.responseURL)) {
						return;
					}

					try {
						const json =
							this.responseType === 'json'
								? this.response
								: JSON.parse(this.responseText);

						captureResponse(json, requested, requestPage, sequence);
					} catch (_) {}
				},
				{ once: true }
			);
		}

		return originalSend.apply(this, args);
	};
}
