(() => {
	if (location.protocol !== 'https:' || !navigator.geolocation) {
		return;
	}

	const handler = window.webkit.messageHandlers.wianuGeolocation;
	const geolocation = navigator.geolocation;
	const watches = new Map();
	const pending = new Set();
	let nextWatchID = 1;

	function readOptions(options) {
		const maximumAge = Number(options?.maximumAge);
		const timeout = Number(options?.timeout);

		return {
			highAccuracy: Boolean(options?.enableHighAccuracy),
			maximumAge: maximumAge > 0 ? Math.min(maximumAge, 4294967295) : 0,
			timeout:
				Number.isNaN(timeout) || timeout === Infinity
					? null
					: Math.max(0, timeout)
		};
	}

	function request(id, options, after = null) {
		pending.add(id);

		return handler
			.postMessage({ id, ...options, after })
			.catch(() => ({
				error: { code: 2, message: 'Location is unavailable.' }
			}))
			.finally(() => pending.delete(id));
	}

	function cancel(id) {
		if (pending.delete(id)) {
			handler.postMessage({ id, cancel: true }).catch(() => {});
		}
	}

	function notify(callback, value) {
		if (typeof callback === 'function') {
			queueMicrotask(() => callback(value));
		}
	}

	geolocation.getCurrentPosition = function (success, failure, options) {
		if (typeof success !== 'function') {
			throw new TypeError('A location success callback is required.');
		}

		request(crypto.randomUUID(), readOptions(options)).then((result) => {
			if (result.position) {
				notify(success, result.position);
			} else if (result.error) {
				notify(failure, result.error);
			}
		});
	};

	geolocation.watchPosition = function (success, failure, options) {
		if (typeof success !== 'function') {
			throw new TypeError('A location success callback is required.');
		}

		const watchID = nextWatchID++;
		const watch = { requestID: null, timer: null };
		const settings = { ...readOptions(options), watch: true };

		async function update(after = null) {
			watch.requestID = crypto.randomUUID();
			const result = await request(
				watch.requestID,
				{ ...settings, watch: true },
				after
			);

			if (!watches.has(watchID)) {
				return;
			}

			if (result.position) {
				notify(success, result.position);
				watch.timer = setTimeout(() => update(result.position.timestamp), 0);
			} else if (result.error) {
				notify(failure, result.error);

				if (result.error.code === 1) {
					watches.delete(watchID);
				} else {
					watch.timer = setTimeout(() => update(after), 1000);
				}
			} else {
				watches.delete(watchID);
			}
		}

		watches.set(watchID, watch);
		update();

		return watchID;
	};

	geolocation.clearWatch = function (watchID) {
		const watch = watches.get(Number(watchID));

		if (watch) {
			watches.delete(Number(watchID));
			clearTimeout(watch.timer);
			cancel(watch.requestID);
		}
	};

	window.addEventListener('pagehide', () => {
		for (const watchID of watches.keys()) {
			geolocation.clearWatch(watchID);
		}

		for (const id of pending) {
			cancel(id);
		}
	});
})();
